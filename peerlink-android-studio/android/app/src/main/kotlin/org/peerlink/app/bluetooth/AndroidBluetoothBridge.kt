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
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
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
import org.peerlink.app.mesh.MeshMessageNotifier
import org.peerlink.core.mesh.voice.AdaptiveJitterBuffer
import org.peerlink.core.mesh.voice.ImaAdpcmCodec
import org.peerlink.core.mesh.voice.Plv1VoiceCrypto
import org.peerlink.core.mesh.voice.VoiceCodecAdapter
import org.peerlink.core.mesh.voice.VoiceFramePacket
import org.peerlink.core.mesh.voice.VoiceMeshRelay
import java.security.SecureRandom
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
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
        private const val FRAME_PLV1: Byte = 3
        private const val MAX_FRAME_BYTES = 640 * 1024

        private const val SAMPLE_RATE = 16000
        private const val PCM_CHUNK_BYTES = 640 // 20ms @ 16kHz 16-bit mono (compressed to 83B IMA-ADPCM)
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
    @Volatile private var activeOutStream: DataOutputStream? = null
    @Volatile private var connectedName: String? = null
    @Volatile private var connectedAddress: String? = null
    private var discoveryReceiverRegistered = false
    private var btStateReceiverRegistered = false

    private val btStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action != BluetoothAdapter.ACTION_STATE_CHANGED) return
            val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
            val adapter = bluetoothAdapter ?: return
            when (state) {
                BluetoothAdapter.STATE_ON -> {
                    if (hasConnectPermission()) {
                        startRfcommServer(adapter)
                    }
                }
                BluetoothAdapter.STATE_OFF, BluetoothAdapter.STATE_TURNING_OFF -> {
                    isServerRunning.set(false)
                    try { serverSocket?.close() } catch (_: Exception) {}
                    serverSocket = null
                    closeActiveSocket()
                }
            }
        }
    }

    private val isServerRunning = AtomicBoolean(false)
    private val isVoiceRunning = AtomicBoolean(false)
    @Volatile private var activeVoiceKey: ByteArray? = null
    private val voiceKeyRng = SecureRandom()
    private val isMuted = AtomicBoolean(false)
    private val voiceStreamId = AtomicInteger(1)
    private val voiceSeq = AtomicInteger(0)
    private val codecAdapter = VoiceCodecAdapter()
    private val jitterBuffer = AdaptiveJitterBuffer()
    @Volatile private var lastDecodedPcm: ByteArray? = null
    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private val pcmWriteLock = java.util.concurrent.locks.ReentrantLock()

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
                        if (!name.isNullOrBlank() && isChatCapableDevice(device, name)) {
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
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    if (!hasConnectPermission()) return
                    val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    val state = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_NONE)
                    if (device != null) {
                        val name = try { device.name } catch (_: SecurityException) { null } ?: device.address
                        when (state) {
                            BluetoothDevice.BOND_BONDING -> emit(mapOf(
                                "event" to "bond_state",
                                "id" to device.address,
                                "name" to name,
                                "state" to "bonding"
                            ))
                            BluetoothDevice.BOND_BONDED -> {
                                emit(mapOf(
                                    "event" to "bond_state",
                                    "id" to device.address,
                                    "name" to name,
                                    "state" to "bonded"
                                ))
                                emit(mapOf(
                                    "event" to "device",
                                    "id" to device.address,
                                    "name" to name,
                                    "rssi" to 0,
                                    "isPaired" to true
                                ))
                            }
                            BluetoothDevice.BOND_NONE -> emit(mapOf(
                                "event" to "bond_state",
                                "id" to device.address,
                                "name" to name,
                                "state" to "none"
                            ))
                        }
                    }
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
        if (!btStateReceiverRegistered) {
            try {
                val stateFilter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activity.registerReceiver(btStateReceiver, stateFilter, Context.RECEIVER_EXPORTED)
                } else {
                    activity.registerReceiver(btStateReceiver, stateFilter)
                }
                btStateReceiverRegistered = true
            } catch (_: Exception) {}
        }
        // Automatically listen for incoming Bluetooth Classic messages in real time on launch
        // so WhatsApp-style notifications arrive even before opening the Chat/Bluetooth screen.
        bluetoothAdapter?.let { adapter ->
            if (adapter.isEnabled && hasConnectPermission()) {
                startRfcommServer(adapter)
            }
        }
        org.peerlink.app.mesh.ChatNotificationActionReceiver.replyHandler = { convId, text ->
            val currentAddr = connectedAddress
            if (currentAddr != null && convId == "bt:$currentAddr" && activeSocket?.isConnected == true) {
                val json = JSONObject().apply {
                    put("type", "text")
                    put("text", text)
                    put("timestamp", System.currentTimeMillis())
                    put("sizeBytes", text.toByteArray(Charsets.UTF_8).size)
                }
                writeFrame(FRAME_JSON, json.toString().toByteArray(Charsets.UTF_8))
            } else {
                false
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        bluetoothAdapter?.let { adapter ->
            if (adapter.isEnabled && hasConnectPermission()) {
                startRfcommServer(adapter)
            }
        }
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

    @SuppressLint("MissingPermission")
    private fun isChatCapableDevice(device: BluetoothDevice, name: String): Boolean {
        val major = try { device.bluetoothClass?.majorDeviceClass } catch (_: SecurityException) { null }
        when (major) {
            android.bluetooth.BluetoothClass.Device.Major.AUDIO_VIDEO,
            android.bluetooth.BluetoothClass.Device.Major.WEARABLE,
            android.bluetooth.BluetoothClass.Device.Major.HEALTH,
            android.bluetooth.BluetoothClass.Device.Major.IMAGING,
            android.bluetooth.BluetoothClass.Device.Major.PERIPHERAL,
            android.bluetooth.BluetoothClass.Device.Major.TOY -> return false
            android.bluetooth.BluetoothClass.Device.Major.PHONE,
            android.bluetooth.BluetoothClass.Device.Major.COMPUTER -> return true
        }
        val lower = name.lowercase()
        val blockedKeywords = listOf(
            "airpod", "airdope", "buds", "earbud", "earphone", "headset", "headphone",
            "speaker", "soundbar", "neckband", "rockerz", "tws", "pods",
            "watch", "band", "fitbit", "keyboard", "mouse", "gamepad", "controller",
            "jbl", "bose", "marshall", "boat ", "boult", "noise ", "smart tv", "car audio"
        )
        return blockedKeywords.none { lower.contains(it) }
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
            "makeDiscoverable" -> {
                if (adapter == null || !adapter.isEnabled) {
                    result.success(false)
                    return
                }
                if (!hasConnectPermission()) {
                    result.error("PERMISSION_DENIED", "BLUETOOTH_CONNECT permission required", null)
                    return
                }
                try {
                    val intent = Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).apply {
                        putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120)
                    }
                    activity.startActivity(intent)
                    startRfcommServer(adapter)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("BT_DISCOVERABLE_FAILED", e.message, null)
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
                    // Emit bonded (already paired) phone/computer devices only (exclude earbuds/speakers/wearables)
                    adapter.bondedDevices?.forEach { dev ->
                        val name = try { dev.name } catch (_: SecurityException) { null }
                        if (!name.isNullOrBlank() && isChatCapableDevice(dev, name)) {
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
                            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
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
                val peerName = call.argument<String>("peerName")
                if (adapter == null || !adapter.isEnabled || (address.isNullOrBlank() && peerName.isNullOrBlank()) || !hasConnectPermission()) {
                    result.success(false)
                    return
                }
                connectToDevice(adapter, address.orEmpty(), peerName, result)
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
                    if (type == "call_offer") {
                        val key = ByteArray(Plv1VoiceCrypto.KEY_BYTES)
                        voiceKeyRng.nextBytes(key)
                        activeVoiceKey = key
                        put("voiceKey", Base64.encodeToString(key, Base64.NO_WRAP))
                    } else if (type == "call_end" || type == "call_decline") {
                        activeVoiceKey = null
                    }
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
            "getVoiceDiagnostics" -> {
                val hasRfcomm = activeSocket?.isConnected == true
                result.success(mapOf(
                    "transport" to if (hasRfcomm) "RFCOMM" else "NONE",
                    "isVoiceRunning" to isVoiceRunning.get(),
                    "jitterMs" to jitterBuffer.jitterMs,
                    "targetDelayMs" to jitterBuffer.targetDelayMs,
                    "droppedLate" to jitterBuffer.droppedLate,
                    "droppedOverflow" to jitterBuffer.droppedOverflow,
                    "concealedCount" to jitterBuffer.concealedCount,
                    "streamId" to (voiceStreamId.get() and 0xFFFF),
                    "encrypted" to (activeVoiceKey != null)
                ))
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
                while (isServerRunning.get() && adapter.isEnabled) {
                    try {
                        if (serverSocket == null) {
                            serverSocket = adapter.listenUsingRfcommWithServiceRecord(SERVICE_NAME, SERVICE_UUID)
                        }
                        val socket = serverSocket?.accept() ?: continue
                        handleConnectedSocket(socket)
                    } catch (e: IOException) {
                        if (!isServerRunning.get()) break
                        try { serverSocket?.close() } catch (_: Exception) {}
                        serverSocket = null
                        try { Thread.sleep(600) } catch (_: InterruptedException) { break }
                    }
                }
            } catch (e: Exception) {
                emit(mapOf("event" to "error", "message" to "RFCOMM server error: ${e.message}"))
            } finally {
                isServerRunning.set(false)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun resolveTargetDevice(adapter: BluetoothAdapter, address: String, peerName: String?): BluetoothDevice? {
        // 1. Direct lookup if address is already bonded
        if (address.isNotBlank()) {
            val direct = try { adapter.getRemoteDevice(address) } catch (_: Exception) { null }
            if (direct != null && direct.bondState == BluetoothDevice.BOND_BONDED) return direct
        }
        // 2. Fallback: match a bonded Classic BT device by name (handles BLE random private addresses!)
        if (!peerName.isNullOrBlank()) {
            val wanted = peerName.trim()
            val byName = adapter.bondedDevices?.firstOrNull { dev ->
                val n = try { dev.name } catch (_: SecurityException) { null }
                n != null && n.trim().equals(wanted, ignoreCase = true)
            }
            if (byName != null) return byName
        }
        // 3. Last resort: raw address (for initiating a brand-new pairing request)
        return if (address.isNotBlank()) {
            try { adapter.getRemoteDevice(address) } catch (_: Exception) { null }
        } else {
            null
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectToDevice(adapter: BluetoothAdapter, address: String, peerName: String?, result: MethodChannel.Result) {
        ioExecutor.execute {
            var responded = false
            try {
                if (hasScanPermission() && adapter.isDiscovering) {
                    adapter.cancelDiscovery()
                }
                val device = resolveTargetDevice(adapter, address, peerName)
                if (device == null) {
                    mainHandler.post { result.success(false) }
                    return@execute
                }
                // If an active socket to THIS exact device is already open, reuse it instead of tearing it down!
                val existing = activeSocket
                if (existing != null && existing.isConnected && connectedAddress == device.address) {
                    mainHandler.post { result.success(true) }
                    return@execute
                }
                // If never paired before, trigger in-app Android pairing dialog directly
                if (device.bondState != BluetoothDevice.BOND_BONDED) {
                    device.createBond()
                    responded = true
                    mainHandler.post {
                        result.success(false)
                        emit(mapOf(
                            "event" to "error",
                            "message" to "Pairing request sent — confirm on both phones, then tap again to connect."
                        ))
                    }
                    return@execute
                }
                // Try secure RFCOMM -> insecure RFCOMM -> reflection channel 1 fallback (cross-OEM rescue)
                val socket = try {
                    device.createRfcommSocketToServiceRecord(SERVICE_UUID).also { it.connect() }
                } catch (_: IOException) {
                    try {
                        device.createInsecureRfcommSocketToServiceRecord(SERVICE_UUID).also { it.connect() }
                    } catch (_: IOException) {
                        val method = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                        (method.invoke(device, 1) as BluetoothSocket).also { it.connect() }
                    }
                }
                // Register activeSocket BEFORE resolving result.success(true) so immediate sendPacket() never sees null!
                attachConnectedSocket(socket)
                responded = true
                mainHandler.post { result.success(true) }
                readSocketLoop(socket)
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
    private fun attachConnectedSocket(socket: BluetoothSocket) {
        val remoteAddr = socket.remoteDevice?.address
        val existing = activeSocket
        // Keep the existing healthy socket if both phones raced and connected to each other at once
        if (existing != null && existing !== socket && existing.isConnected && connectedAddress == remoteAddr) {
            try { socket.close() } catch (_: Exception) {}
            return
        }
        closeActiveSocket()
        activeSocket = socket
        activeOutStream = try { DataOutputStream(socket.outputStream) } catch (_: IOException) { null }
        connectedAddress = remoteAddr
        connectedName = try { socket.remoteDevice?.name } catch (_: SecurityException) { null } ?: connectedAddress ?: "Bluetooth Peer"

        emit(mapOf(
            "event" to "connection",
            "state" to "connected",
            "id" to connectedAddress,
            "name" to connectedName
        ))
    }

    @SuppressLint("MissingPermission")
    private fun handleConnectedSocket(socket: BluetoothSocket) {
        val remoteAddr = socket.remoteDevice?.address
        val existing = activeSocket
        if (existing != null && existing !== socket && existing.isConnected && connectedAddress == remoteAddr) {
            // Tie-breaker: keep the existing live connection instead of killing both sides
            try { socket.close() } catch (_: Exception) {}
            return
        }
        attachConnectedSocket(socket)
        readSocketLoop(socket)
    }

    private fun readSocketLoop(socket: BluetoothSocket) {
        try {
            val input = DataInputStream(socket.inputStream)
            while (socket.isConnected) {
                val frameType = input.readByte()
                if (frameType != FRAME_JSON && frameType != FRAME_PCM && frameType != FRAME_PLV1) {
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
                    FRAME_PLV1 -> handleIncomingPlv1(buf)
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
                "text", "file" -> {
                    emit(mapOf(
                        "event" to "payload",
                        "id" to "bt_${System.currentTimeMillis()}",
                        "senderDeviceId" to fromId,
                        "senderName" to fromName,
                        "text" to text,
                        "fileName" to json.optString("fileName", null),
                        "sizeBytes" to json.optInt("sizeBytes", text.length),
                        "timestamp" to json.optLong("timestamp", System.currentTimeMillis())
                    ))
                    // Post WhatsApp-style Android notification for every incoming BT message
                    val notifBody = if (type == "file") "Sent file: ${json.optString("fileName", text)}" else text
                    if (notifBody.isNotBlank()) {
                        MeshMessageNotifier.showMessage(activity, fromName, notifBody, "bt:$fromId")
                    }
                }
                "call_offer", "call_accept", "call_decline", "call_end" -> {
                    if (type == "call_offer") {
                        val vkB64 = json.optString("voiceKey", "")
                        activeVoiceKey = if (vkB64.isNotEmpty()) {
                            try {
                                val decoded = Base64.decode(vkB64, Base64.NO_WRAP)
                                if (decoded.size == Plv1VoiceCrypto.KEY_BYTES) decoded else null
                            } catch (_: Throwable) { null }
                        } else null
                    } else if (type == "call_end" || type == "call_decline") {
                        activeVoiceKey = null
                    }
                    emit(mapOf(
                        "event" to "call_signal",
                        "signal" to type,
                        "senderDeviceId" to fromId,
                        "senderName" to fromName,
                        "encrypted" to (activeVoiceKey != null)
                    ))
                }
            }
        } catch (_: Exception) {}
    }

    private fun writeFrame(type: Byte, data: ByteArray): Boolean {
        val socket = activeSocket ?: return false
        val out = activeOutStream ?: return false
        if (!socket.isConnected) return false
        // For voice frames, drop rather than block control/chat packets if busy
        val isVoice = (type == FRAME_PCM || type == FRAME_PLV1)
        if (isVoice) {
            if (!pcmWriteLock.tryLock()) return true
            return try {
                out.writeByte(type.toInt())
                out.writeInt(data.size)
                out.write(data)
                out.flush()
                true
            } catch (_: IOException) {
                false
            } finally {
                pcmWriteLock.unlock()
            }
        }
        pcmWriteLock.lock()
        return try {
            out.writeByte(type.toInt())
            out.writeInt(data.size)
            out.write(data)
            out.flush()
            true
        } catch (_: IOException) {
            false
        } finally {
            pcmWriteLock.unlock()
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
            val trackBufSize = maxOf(if (minTrackBuf > 0) minTrackBuf else PCM_CHUNK_BYTES * 4, PCM_CHUNK_BYTES * 4)
            val track = AudioTrack.Builder()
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
                .setBufferSizeInBytes(trackBufSize)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .build()
            if (track.state != AudioTrack.STATE_INITIALIZED) {
                try { track.release() } catch (_: Exception) {}
                emit(mapOf("event" to "error", "message" to "Speaker output failed to initialize."))
                stopVoiceLoop()
                return
            }
            track.play()
            audioTrack = track

            val minRecBuf = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            val recBufSize = maxOf(if (minRecBuf > 0) minRecBuf else PCM_CHUNK_BYTES * 4, PCM_CHUNK_BYTES * 4)
            var rec = try {
                AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    recBufSize
                )
            } catch (_: Exception) { null }
            // Fallback to plain MIC source if VOICE_COMMUNICATION fails on OEM audio HAL
            if (rec == null || rec.state != AudioRecord.STATE_INITIALIZED) {
                try { rec?.release() } catch (_: Exception) {}
                rec = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    recBufSize
                )
            }
            if (rec.state != AudioRecord.STATE_INITIALIZED) {
                try { rec.release() } catch (_: Exception) {}
                emit(mapOf("event" to "error", "message" to "Microphone failed to initialize. Check Microphone permission."))
                stopVoiceLoop()
                return
            }
            // Attach hardware echo cancellation & noise suppression when supported
            try {
                if (AcousticEchoCanceler.isAvailable()) {
                    echoCanceler = AcousticEchoCanceler.create(rec.audioSessionId)?.apply { enabled = true }
                }
            } catch (_: Exception) {}
            try {
                if (NoiseSuppressor.isAvailable()) {
                    noiseSuppressor = NoiseSuppressor.create(rec.audioSessionId)?.apply { enabled = true }
                }
            } catch (_: Exception) {}
            rec.startRecording()
            audioRecord = rec

            val activeCodec = codecAdapter.selectBest(false)
            activeCodec.reset()
            jitterBuffer.clear()
            lastDecodedPcm = null
            val currentStreamId = voiceStreamId.incrementAndGet() and 0xFFFF
            voiceSeq.set(0)

            pcmPlaybackQueue.clear()
            pcmPlaybackRunning = true
            // Playout loop: monotonic 20 ms deadline (zero cumulative drift) + adaptive jitter buffer
            ioExecutor.execute {
                try { android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO) } catch (_: Throwable) {}
                val frameNs = AdaptiveJitterBuffer.FRAME_MS * 1_000_000L
                var nextTickNs = System.nanoTime()
                while (pcmPlaybackRunning && isVoiceRunning.get()) {
                    try {
                        val plv1 = jitterBuffer.pollPlayout()
                        if (plv1 != null) {
                            if (!plv1.isKeepalive) {
                                val codec = codecAdapter.get(plv1.codec)
                                val pcm = codec?.decodeToPcm16k(plv1.payload) ?: ImaAdpcmCodec.decodeAdpcm8kToPcm16k(plv1.payload)
                                if (pcm.isNotEmpty()) {
                                    lastDecodedPcm = pcm
                                    audioTrack?.write(pcm, 0, pcm.size, AudioTrack.WRITE_BLOCKING)
                                }
                            }
                        } else {
                            // Non-blocking check for legacy raw PCM so PLC is never delayed by 20 ms!
                            val legacyFrame = pcmPlaybackQueue.poll()
                            if (legacyFrame != null) {
                                audioTrack?.write(legacyFrame, 0, legacyFrame.size, AudioTrack.WRITE_BLOCKING)
                            } else if (jitterBuffer.size() > 0) {
                                val plc = AdaptiveJitterBuffer.concealFadeOut(lastDecodedPcm)
                                if (plc.isNotEmpty()) {
                                    lastDecodedPcm = plc
                                    audioTrack?.write(plc, 0, plc.size, AudioTrack.WRITE_BLOCKING)
                                }
                            }
                        }
                        nextTickNs += frameNs
                        val remainingNs = nextTickNs - System.nanoTime()
                        if (remainingNs > 0L) {
                            java.util.concurrent.locks.LockSupport.parkNanos(remainingNs)
                        } else if (remainingNs < -frameNs * 4L) {
                            // Resync clock if OS paused the thread
                            nextTickNs = System.nanoTime()
                        }
                    } catch (_: Throwable) {}
                }
            }

            // Capture loop: 20 ms frames -> VAD/DTX -> IMA-ADPCM 4-bit (~7.7x smaller) -> PLV1
            ioExecutor.execute {
                try { android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO) } catch (_: Throwable) {}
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
                            // Stream continuous compressed frames (83 B * 50/s = ~4.1 KB/s) on 1-to-1
                            // live calls to avoid VAD cut-in/cut-out and sequence-jump radio static.
                            val seq = voiceSeq.getAndIncrement() and 0xFFFF
                            val encoded = activeCodec.encodePcm16k(buf, read)
                            var flags = if (seq < 5) VoiceFramePacket.FLAG_KEYFRAME.toInt() else 0
                            val key = activeVoiceKey
                            val outPayload = if (key != null) {
                                try {
                                    val enc = Plv1VoiceCrypto.encryptPayload(key, encoded)
                                    flags = flags or VoiceFramePacket.FLAG_ENCRYPTED.toInt()
                                    enc
                                } catch (_: Throwable) {
                                    encoded
                                }
                            } else {
                                encoded
                            }
                            val packet = VoiceFramePacket(
                                VoiceFramePacket.VERSION,
                                flags,
                                activeCodec.codecId,
                                currentStreamId,
                                VoiceMeshRelay.DEFAULT_MAX_TTL,
                                0,
                                seq,
                                now,
                                outPayload
                            )
                            if (!writeFrame(FRAME_PLV1, packet.encode())) break
                        }
                    }
                }
            }
        } catch (e: Exception) {
            emit(mapOf("event" to "error", "message" to "Audio stream failed: ${e.message}"))
            stopVoiceLoop()
        }
    }

    private val pcmPlaybackQueue = java.util.concurrent.LinkedBlockingQueue<ByteArray>(6)
    @Volatile private var pcmPlaybackRunning = false

    private fun handleIncomingPlv1(data: ByteArray) {
        if (!isVoiceRunning.get()) return
        try {
            val pkt = VoiceFramePacket.decode(data)
            val isEnc = (pkt.flags and VoiceFramePacket.FLAG_ENCRYPTED.toInt()) != 0
            val finalPkt = if (isEnc) {
                val key = activeVoiceKey ?: return
                val plain = Plv1VoiceCrypto.decryptPayload(key, pkt.payload)
                VoiceFramePacket(
                    pkt.version,
                    pkt.flags and VoiceFramePacket.FLAG_ENCRYPTED.toInt().inv(),
                    pkt.codec,
                    pkt.streamId,
                    pkt.ttl,
                    pkt.hopCount,
                    pkt.seq,
                    pkt.timestampMs,
                    plain
                )
            } else {
                pkt
            }
            jitterBuffer.offer(finalPkt, System.currentTimeMillis())
        } catch (_: Throwable) {
            // Reject malformed or unauthenticated voice frame safely
        }
    }

    private fun playIncomingPcm(data: ByteArray) {
        if (!isVoiceRunning.get()) return
        // Drop oldest queued frame instead of letting latency spiral on slow links
        if (!pcmPlaybackQueue.offer(data)) {
            pcmPlaybackQueue.poll()
            pcmPlaybackQueue.offer(data)
        }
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
        pcmPlaybackRunning = false
        pcmPlaybackQueue.clear()
        try { echoCanceler?.release() } catch (_: Exception) {}
        echoCanceler = null
        try { noiseSuppressor?.release() } catch (_: Exception) {}
        noiseSuppressor = null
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
        activeVoiceKey = null
        val prevId = connectedAddress
        val prevName = connectedName
        activeOutStream = null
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
        if (btStateReceiverRegistered) {
            try { activity.unregisterReceiver(btStateReceiver) } catch (_: Exception) {}
            btStateReceiverRegistered = false
        }
        org.peerlink.app.mesh.ChatNotificationActionReceiver.replyHandler = null
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        ioExecutor.shutdownNow()
    }
}
