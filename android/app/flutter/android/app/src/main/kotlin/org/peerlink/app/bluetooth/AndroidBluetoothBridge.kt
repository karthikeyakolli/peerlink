package org.peerlink.app.bluetooth

import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.sqrt

/**
 * Native Android Bluetooth Classic (RFCOMM) bridge for real-time:
 * - Nearby & bonded device discovery
 * - Offline P2P text messaging & small file transfer (< 512 KB)
 * - Voice intercom signaling + live 16kHz PCM AudioRecord / AudioTrack streaming
 */
class AndroidBluetoothBridge(private val activity: Activity) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "org.peerlink/bluetooth"
        const val EVENT_CHANNEL = "org.peerlink/bluetooth_events"
        private const val SERVICE_NAME = "PeerLinkRFCOMM"
        private val SERVICE_UUID: UUID = UUID.fromString("8c7f3e90-7d4b-4a12-9b1e-0f5a3e2c1d01")

        private const val FRAME_JSON: Byte = 1
        private const val FRAME_PCM: Byte = 2
        private const val MAX_FRAME_BYTES = 640 * 1024

        private const val SAMPLE_RATE = 16000
        private const val PCM_CHUNK_BYTES = 1280 // 40ms @ 16kHz 16-bit mono
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newCachedThreadPool()
    private val writeLock = Any()

    private var eventSink: EventChannel.EventSink? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null

    private val bluetoothAdapter: BluetoothAdapter?
        get() = (activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private val audioManager: AudioManager?
        get() = activity.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

    @Volatile private var serverSocket: BluetoothServerSocket? = null
    @Volatile private var activeSocket: BluetoothSocket? = null
    @Volatile private var connectedName: String? = null
    @Volatile private var connectedAddress: String? = null
    private var discoveryReceiverRegistered = false

    private val isServerRunning = AtomicBoolean(false)
    private val isVoiceRunning = AtomicBoolean(false)
    private val isMuted = AtomicBoolean(false)
    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null

    private val discoveryReceiver = object : BroadcastReceiver() {
        @SuppressLint("MissingPermission")
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                BluetoothDevice.ACTION_FOUND -> {
                    if (!hasConnectPermission()) return
                    val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    if (device != null) {
                        val rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, -70).toInt()
                        val name = try { device.name } catch (_: SecurityException) { null }
                        if (!name.isNullOrBlank()) {
                            emit(mapOf(
                                "event" to "device",
                                "id" to device.address,
                                "name" to name,
                                "rssi" to rssi,
                                "isPaired" to (device.bondState == BluetoothDevice.BOND_BONDED)
                            ))
                        }
                    }
                }
                BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                    emit(mapOf("event" to "scan_finished"))
                }
            }
        }
    }

    fun register(flutterEngine: FlutterEngine) {
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    @SuppressLint("MissingPermission")
    private fun resolveLocalDeviceName(adapter: BluetoothAdapter?): String {
        val globalName = try {
            android.provider.Settings.Global.getString(
                activity.contentResolver,
                android.provider.Settings.Global.DEVICE_NAME
            )
        } catch (_: Exception) {
            null
        }
        if (!globalName.isNullOrBlank()) return globalName.trim()

        val btName = try {
            if (hasConnectPermission()) adapter?.name else null
        } catch (_: Exception) {
            null
        }
        if (!btName.isNullOrBlank()) return btName.trim()

        val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
        val model = Build.MODEL?.trim().orEmpty()
        return when {
            model.isNotEmpty() && manufacturer.isNotEmpty() &&
                !model.startsWith(manufacturer, ignoreCase = true) ->
                "${manufacturer.replaceFirstChar { it.uppercase() }} $model"
            model.isNotEmpty() -> model
            else -> "Android Device"
        }
    }

    private fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
        }
    }

    private fun hasConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(activity, android.Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(activity, android.Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun hasRecordPermission(): Boolean {
        return ContextCompat.checkSelfPermission(activity, android.Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
    }

    @SuppressLint("MissingPermission")
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val adapter = bluetoothAdapter
        when (call.method) {
            "isAvailable" -> result.success(adapter != null)
            "isEnabled" -> result.success(adapter?.isEnabled == true)
            "getLocalDeviceName" -> result.success(resolveLocalDeviceName(adapter))
            "requestEnable" -> {
                if (adapter == null) {
                    result.success(false)
                    return
                }
                if (adapter.isEnabled) {
                    result.success(true)
                    return
                }
                if (!hasConnectPermission()) {
                    result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission required", null)
                    return
                }
                try {
                    val intent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
                    activity.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("BT_ENABLE_FAILED", e.message, null)
                }
            }
            "startScan" -> {
                if (adapter == null || !adapter.isEnabled) {
                    result.success(false)
                    return
                }
                if (!hasConnectPermission()) {
                    result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission required", null)
                    return
                }
                try {
                    // Emit bonded (already paired) devices immediately
                    adapter.bondedDevices?.forEach { dev ->
                        val name = try { dev.name } catch (_: SecurityException) { null }
                        if (!name.isNullOrBlank()) {
                            emit(mapOf(
                                "event" to "device",
                                "id" to dev.address,
                                "name" to name,
                                "rssi" to -55,
                                "isPaired" to true
                            ))
                        }
                    }
                    if (!discoveryReceiverRegistered) {
                        val filter = IntentFilter().apply {
                            addAction(BluetoothDevice.ACTION_FOUND)
                            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            activity.registerReceiver(discoveryReceiver, filter, Context.RECEIVER_EXPORTED)
                        } else {
                            activity.registerReceiver(discoveryReceiver, filter)
                        }
                        discoveryReceiverRegistered = true
                    }
                    if (hasScanPermission()) {
                        if (adapter.isDiscovering) adapter.cancelDiscovery()
                        adapter.startDiscovery()
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("BT_SCAN_FAILED", e.message, null)
                }
            }
            "stopScan" -> {
                try {
                    if (adapter != null && hasScanPermission() && adapter.isDiscovering) {
                        adapter.cancelDiscovery()
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
            "startServer" -> {
                if (adapter == null || !adapter.isEnabled || !hasConnectPermission()) {
                    result.success(false)
                    return
                }
                startRfcommServer(adapter)
                result.success(true)
            }
            "connect" -> {
                val address = call.argument<String>("address")
                if (adapter == null || !adapter.isEnabled || address.isNullOrBlank() || !hasConnectPermission()) {
                    result.success(false)
                    return
                }
                connectToDevice(adapter, address, result)
            }
            "disconnect" -> {
                closeActiveSocket()
                result.success(true)
            }
            "sendPacket" -> {
                val type = call.argument<String>("type") ?: "text"
                val text = call.argument<String>("text") ?: ""
                val fileName = call.argument<String>("fileName")
                val bytes = call.argument<ByteArray>("bytes")
                val json = JSONObject().apply {
                    put("type", type)
                    put("text", text)
                    put("timestamp", System.currentTimeMillis())
                    if (!fileName.isNullOrBlank()) put("fileName", fileName)
                    if (bytes != null) {
                        put("sizeBytes", bytes.size)
                        put("bytesBase64", Base64.encodeToString(bytes, Base64.NO_WRAP))
                    } else {
                        put("sizeBytes", text.toByteArray(Charsets.UTF_8).size)
                    }
                }
                ioExecutor.execute {
                    val ok = writeFrame(FRAME_JSON, json.toString().toByteArray(Charsets.UTF_8))
                    mainHandler.post { result.success(ok) }
                }
            }
            "startVoiceStream" -> {
                if (!hasRecordPermission()) {
                    result.error("PERMISSION_DENIED", "RECORD_AUDIO permission required for Bluetooth voice calls", null)
                    return
                }
                if (activeSocket == null || activeSocket?.isConnected != true) {
                    result.error("NOT_CONNECTED", "Connect to a Bluetooth peer first", null)
                    return
                }
                startVoiceLoop()
                result.success(true)
            }
            "stopVoiceStream" -> {
                stopVoiceLoop()
                result.success(true)
            }
            "setMuted" -> {
                val muted = call.argument<Boolean>("muted") ?: false
                isMuted.set(muted)
                result.success(true)
            }
            "setSpeakerOn" -> {
                val speakerOn = call.argument<Boolean>("speakerOn") ?: true
                try {
                    audioManager?.mode = AudioManager.MODE_IN_COMMUNICATION
                    @Suppress("DEPRECATION")
                    audioManager?.isSpeakerphoneOn = speakerOn
                } catch (_: Exception) {}
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startRfcommServer(adapter: BluetoothAdapter) {
        if (isServerRunning.getAndSet(true)) return
        ioExecutor.execute {
            try {
                serverSocket = adapter.listenUsingRfcommWithServiceRecord(SERVICE_NAME, SERVICE_UUID)
                while (isServerRunning.get()) {
                    val socket = try {
                        serverSocket?.accept()
                    } catch (_: IOException) {
                        break
                    } ?: break
                    handleConnectedSocket(socket)
                }
            } catch (e: Exception) {
                emit(mapOf("event" to "error", "message" to "RFCOMM server error: ${e.message}"))
            } finally {
                isServerRunning.set(false)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectToDevice(adapter: BluetoothAdapter, address: String, result: MethodChannel.Result) {
        ioExecutor.execute {
            var responded = false
            try {
                if (hasScanPermission() && adapter.isDiscovering) {
                    adapter.cancelDiscovery()
                }
                val device = adapter.getRemoteDevice(address)
                val socket = device.createRfcommSocketToServiceRecord(SERVICE_UUID)
                socket.connect()
                responded = true
                mainHandler.post { result.success(true) }
                handleConnectedSocket(socket)
            } catch (e: Exception) {
                if (!responded) {
                    mainHandler.post {
                        result.success(false)
                        emit(mapOf("event" to "error", "message" to "Bluetooth connect failed: ${e.message}"))
                    }
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun handleConnectedSocket(socket: BluetoothSocket) {
        closeActiveSocket()
        activeSocket = socket
        connectedAddress = socket.remoteDevice?.address
        connectedName = try { socket.remoteDevice?.name } catch (_: SecurityException) { null } ?: connectedAddress ?: "Bluetooth Peer"

        emit(mapOf(
            "event" to "connection",
            "state" to "connected",
            "id" to connectedAddress,
            "name" to connectedName
        ))

        try {
            val input = DataInputStream(socket.inputStream)
            while (socket.isConnected) {
                val frameType = input.readByte()
                if (frameType != FRAME_JSON && frameType != FRAME_PCM) {
                    emit(mapOf("event" to "error", "message" to "Rejected unexpected Bluetooth frame type"))
                    break
                }
                val length = input.readInt()
                if (length <= 0 || length > MAX_FRAME_BYTES) {
                    emit(mapOf("event" to "error", "message" to "Rejected out-of-bounds Bluetooth frame"))
                    break
                }
                val buf = ByteArray(length)
                input.readFully(buf)

                when (frameType) {
                    FRAME_JSON -> handleJsonFrame(String(buf, Charsets.UTF_8))
                    FRAME_PCM -> playIncomingPcm(buf)
                }
            }
        } catch (_: IOException) {
            // Peer disconnected
        } finally {
            stopVoiceLoop()
            if (activeSocket === socket) {
                closeActiveSocket()
            }
        }
    }

    private fun handleJsonFrame(raw: String) {
        try {
            val json = JSONObject(raw)
            val type = json.optString("type", "text")
            val text = json.optString("text", "")
            val fromId = connectedAddress ?: "bt_peer"
            val fromName = connectedName ?: "Bluetooth Peer"

            when (type) {
                "text", "file" -> emit(mapOf(
                    "event" to "payload",
                    "id" to "bt_${System.currentTimeMillis()}",
                    "senderDeviceId" to fromId,
                    "senderName" to fromName,
                    "text" to text,
                    "fileName" to json.optString("fileName", null),
                    "sizeBytes" to json.optInt("sizeBytes", text.length),
                    "timestamp" to json.optLong("timestamp", System.currentTimeMillis())
                ))
                "call_offer", "call_accept", "call_decline", "call_end" -> emit(mapOf(
                    "event" to "call_signal",
                    "signal" to type,
                    "senderDeviceId" to fromId,
                    "senderName" to fromName
                ))
            }
        } catch (_: Exception) {}
    }

    private fun writeFrame(type: Byte, data: ByteArray): Boolean {
        val socket = activeSocket ?: return false
        if (!socket.isConnected) return false
        return synchronized(writeLock) {
            try {
                val out = DataOutputStream(socket.outputStream)
                out.writeByte(type.toInt())
                out.writeInt(data.size)
                out.write(data)
                out.flush()
                true
            } catch (_: IOException) {
                false
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun startVoiceLoop() {
        if (isVoiceRunning.getAndSet(true)) return
        try {
            audioManager?.mode = AudioManager.MODE_IN_COMMUNICATION
            @Suppress("DEPRECATION")
            audioManager?.isSpeakerphoneOn = true

            val minTrackBuf = AudioTrack.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_OUT_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            audioTrack = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(SAMPLE_RATE)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setBufferSizeInBytes(maxOf(minTrackBuf, PCM_CHUNK_BYTES * 2))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build().also { it.play() }

            val minRecBuf = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minRecBuf, PCM_CHUNK_BYTES * 2)
            ).also { it.startRecording() }

            ioExecutor.execute {
                val buf = ByteArray(PCM_CHUNK_BYTES)
                var lastLevelEmit = 0L
                while (isVoiceRunning.get()) {
                    val rec = audioRecord ?: break
                    val read = rec.read(buf, 0, buf.size)
                    if (read > 0) {
                        val level = if (isMuted.get()) 0.0 else computeRmsLevel(buf, read)
                        val now = System.currentTimeMillis()
                        if (now - lastLevelEmit >= 120) {
                            lastLevelEmit = now
                            emit(mapOf("event" to "audio_level", "level" to level))
                        }
                        if (!isMuted.get()) {
                            val chunk = if (read == buf.size) buf else buf.copyOf(read)
                            if (!writeFrame(FRAME_PCM, chunk)) break
                        }
                    }
                }
            }
        } catch (e: Exception) {
            emit(mapOf("event" to "error", "message" to "Audio stream failed: ${e.message}"))
            stopVoiceLoop()
        }
    }

    private fun playIncomingPcm(data: ByteArray) {
        if (!isVoiceRunning.get()) return
        try {
            audioTrack?.write(data, 0, data.size)
        } catch (_: Exception) {}
    }

    private fun computeRmsLevel(pcm: ByteArray, length: Int): Double {
        var sum = 0.0
        var samples = 0
        var i = 0
        while (i + 1 < length) {
            val sample = (pcm[i].toInt() and 0xFF) or (pcm[i + 1].toInt() shl 8)
            val signed = sample.toShort().toDouble() / 32768.0
            sum += signed * signed
            samples++
            i += 2
        }
        if (samples == 0) return 0.0
        return (sqrt(sum / samples) * 3.5).coerceIn(0.0, 1.0)
    }

    private fun stopVoiceLoop() {
        if (!isVoiceRunning.getAndSet(false)) return
        try { audioRecord?.stop() } catch (_: Exception) {}
        try { audioRecord?.release() } catch (_: Exception) {}
        audioRecord = null
        try { audioTrack?.stop() } catch (_: Exception) {}
        try { audioTrack?.release() } catch (_: Exception) {}
        audioTrack = null
        try { audioManager?.mode = AudioManager.MODE_NORMAL } catch (_: Exception) {}
    }

    private fun closeActiveSocket() {
        stopVoiceLoop()
        val prevId = connectedAddress
        val prevName = connectedName
        try { activeSocket?.close() } catch (_: Exception) {}
        activeSocket = null
        connectedAddress = null
        connectedName = null
        if (prevId != null) {
            emit(mapOf(
                "event" to "connection",
                "state" to "disconnected",
                "id" to prevId,
                "name" to prevName
            ))
        }
    }

    fun dispose() {
        isServerRunning.set(false)
        closeActiveSocket()
        try { serverSocket?.close() } catch (_: Exception) {}
        serverSocket = null
        if (discoveryReceiverRegistered) {
            try { activity.unregisterReceiver(discoveryReceiver) } catch (_: Exception) {}
            discoveryReceiverRegistered = false
        }
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        ioExecutor.shutdownNow()
    }
}
