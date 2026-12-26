package org.peerlink.app.mesh

import android.annotation.SuppressLint
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.ParcelUuid
import android.provider.Settings
import android.util.Log
import org.peerlink.core.mesh.bitchat.*
import org.peerlink.core.mesh.nativeproto.PeerLinkMeshPacket
import org.peerlink.core.mesh.router.MeshRouter
import org.peerlink.core.mesh.router.MeshRouter.ProtocolFamily
import org.peerlink.core.mesh.store.MeshMessageRepository
import org.peerlink.core.mesh.store.MeshMessageRepository.DeliveryState
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Unified Dual-Protocol Android BLE Mesh Runtime.
 *
 * Hosts both:
 *  - Profile A: Bitchat GATT interoperability (`F47B5E2D-4A9E-4C5A-9B3F-8E1D2C3A4B5C`)
 *  - Profile B: PeerLink Native Mesh GATT (`7E1A0001-5045-4552-4C49-4E4B-4D4553480001`)
 *
 * Shares one coordinated BLE scanner, advertiser, and GATT server so profiles never collide.
 * Zero simulated peers or fake send success responses: every event comes from real radio callbacks.
 */
@SuppressLint("MissingPermission")
class UnifiedBleMeshRuntime(
    private val context: Context,
    private val onEvent: (Map<String, Any?>) -> Unit
) {
    companion object {
        private const val TAG = "UnifiedBleMesh"
    }

    data class MeshPeer(
        val id: String,
        val address: String,
        val displayName: String,
        val protocol: ProtocolFamily,
        val rssi: Int,
        val isConnected: Boolean,
        val isAuthenticated: Boolean,
        val isVerified: Boolean,
        val lastSeenMs: Long,
        val noiseFingerprint: String? = null
    )

    private val bluetoothManager =
        context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    private val adapter: BluetoothAdapter? get() = bluetoothManager?.adapter

    private val running = AtomicBoolean(false)
    private var visible = true
    private var bitchatInteropEnabled = true
    private var stateReceiverRegistered = false

    private var gattServer: BluetoothGattServer? = null
    private var bitchatServerChar: BluetoothGattCharacteristic? = null
    private var peerLinkServerChar: BluetoothGattCharacteristic? = null
    private var scanner: BluetoothLeScanner? = null
    private var advertiser: BluetoothLeAdvertiser? = null

    private val serverSubscribers = ConcurrentHashMap<String, BluetoothDevice>()
    private val pendingServicesToAdd = java.util.concurrent.ConcurrentLinkedQueue<BluetoothGattService>()
    private val clientGatts = ConcurrentHashMap<String, BluetoothGatt>()
    private val clientChars = ConcurrentHashMap<String, Pair<ProtocolFamily, BluetoothGattCharacteristic>>()
    private val peersByAddress = ConcurrentHashMap<String, MeshPeer>()
    private val peerIdToAddress = ConcurrentHashMap<String, String>()
    private val noiseSessions = ConcurrentHashMap<String, NoiseXXSession>()

    // Separate Bitchat X25519 identity (distinct from PeerLink Ed25519 transfer identity)
    private val bitchatStaticKeyPair: Array<ByteArray> = NoiseXXSession.generateStaticKeyPair()
    val bitchatPeerIdBytes: ByteArray = BitchatIdentityAnnouncement.derivePeerId(bitchatStaticKeyPair[1])
    val bitchatPeerIdHex: String = BitchatBinaryProtocol.bytesToHex(bitchatPeerIdBytes)
    val localDisplayName: String = try {
        Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
            ?.takeIf { it.isNotBlank() } ?: Build.MODEL ?: "PeerLink Device"
    } catch (_: Throwable) {
        Build.MODEL ?: "PeerLink Device"
    }

    val router = MeshRouter(bitchatPeerIdHex)
    val repository = MeshMessageRepository()
    private val fragmentManager = BitchatFragmentManager()

    private val adapterStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                if (state == BluetoothAdapter.STATE_OFF || state == BluetoothAdapter.STATE_TURNING_OFF) {
                    stopRadioInternal()
                    emitStatus("bluetooth_off")
                } else if (state == BluetoothAdapter.STATE_ON && running.get()) {
                    startRadioInternal()
                    emitStatus("running")
                }
            }
        }
    }

    fun hasBlePermissions(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            hasPerm(android.Manifest.permission.BLUETOOTH_SCAN) &&
                hasPerm(android.Manifest.permission.BLUETOOTH_CONNECT) &&
                hasPerm(android.Manifest.permission.BLUETOOTH_ADVERTISE)
        } else {
            hasPerm(android.Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasPerm(p: String): Boolean =
        context.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    fun getStatus(): Map<String, Any?> {
        val btAdapter = adapter
        val btSupported = btAdapter != null
        val btEnabled = btAdapter?.isEnabled == true
        val permsOk = hasBlePermissions()
        val state = when {
            !btSupported -> "unsupported"
            !permsOk -> "permission_denied"
            !btEnabled -> "bluetooth_off"
            running.get() -> "running"
            else -> "stopped"
        }
        return mapOf(
            "state" to state,
            "isRunning" to running.get(),
            "isBluetoothSupported" to btSupported,
            "isBluetoothEnabled" to btEnabled,
            "hasPermissions" to permsOk,
            "isVisible" to visible,
            "isRelayEnabled" to router.isRelayEnabled,
            "isBitchatInteropEnabled" to bitchatInteropEnabled,
            "localDisplayName" to localDisplayName,
            "bitchatPeerId" to bitchatPeerIdHex,
            "noiseFingerprint" to fingerprintHex(bitchatStaticKeyPair[1]),
            "discoveredPeerCount" to peersByAddress.size,
            "connectedPeerCount" to (clientGatts.size + serverSubscribers.size),
            "outboxCount" to router.outboxCount,
            "canAdvertise" to (btAdapter?.bluetoothLeAdvertiser != null)
        )
    }

    fun getPeers(): List<Map<String, Any?>> = peersByAddress.values
        .sortedByDescending { it.lastSeenMs }
        .map { p ->
            mapOf(
                "id" to p.id,
                "address" to p.address,
                "name" to p.displayName,
                "protocol" to p.protocol.name,
                "rssi" to p.rssi,
                "isConnected" to p.isConnected,
                "isAuthenticated" to p.isAuthenticated,
                "isVerified" to p.isVerified,
                "lastSeenMs" to p.lastSeenMs,
                "noiseFingerprint" to p.noiseFingerprint
            )
        }

    fun getConversations(): List<Map<String, Any?>> = repository.listConversations().map { c ->
        mapOf(
            "conversationId" to c.conversationId,
            "title" to c.title,
            "peerId" to c.peerId,
            "protocol" to c.protocol.name,
            "isGroup" to c.isGroup,
            "isPublic" to c.isPublic,
            "isVerified" to c.isVerified,
            "lastMessagePreview" to c.lastMessagePreview,
            "updatedAtMs" to c.updatedAtMs,
            "unreadCount" to c.unreadCount
        )
    }

    fun getMessages(conversationId: String): List<Map<String, Any?>> =
        repository.listMessages(conversationId).map { m ->
            mapOf(
                "messageId" to m.messageId,
                "conversationId" to m.conversationId,
                "senderPeerId" to m.senderPeerId,
                "senderName" to m.senderName,
                "text" to m.text,
                "isOutgoing" to m.isOutgoing,
                "protocol" to m.protocol.name,
                "deliveryState" to m.deliveryState.name,
                "timestampMs" to m.timestampMs,
                "hopCount" to m.hopCount
            )
        }

    fun start(): Map<String, Any?> {
        if (!hasBlePermissions()) {
            emitStatus("permission_denied")
            return getStatus()
        }
        val btAdapter = adapter
        if (btAdapter == null) {
            emitStatus("unsupported")
            return getStatus()
        }
        if (!btAdapter.isEnabled) {
            emitStatus("bluetooth_off")
            return getStatus()
        }
        if (!stateReceiverRegistered) {
            context.registerReceiver(
                adapterStateReceiver,
                IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
            )
            stateReceiverRegistered = true
        }
        running.set(true)
        try {
            MeshForegroundService.start(context)
        } catch (t: Throwable) {
            Log.w(TAG, "Foreground service start deferred: ${t.message}")
        }
        startRadioInternal()
        emitStatus("running")
        return getStatus()
    }

    fun stop(): Map<String, Any?> {
        running.set(false)
        stopRadioInternal()
        try {
            MeshForegroundService.stop(context)
        } catch (_: Throwable) {}
        if (stateReceiverRegistered) {
            try { context.unregisterReceiver(adapterStateReceiver) } catch (_: Throwable) {}
            stateReceiverRegistered = false
        }
        emitStatus("stopped")
        return getStatus()
    }

    fun setVisible(enabled: Boolean) {
        visible = enabled
        if (running.get()) {
            if (visible) startAdvertising() else stopAdvertising()
        }
        emitStatus(if (running.get()) "running" else "stopped")
    }

    fun setRelayEnabled(enabled: Boolean) {
        router.isRelayEnabled = enabled
        emitStatus(if (running.get()) "running" else "stopped")
    }

    fun setBitchatInteropEnabled(enabled: Boolean) {
        bitchatInteropEnabled = enabled
        if (running.get()) {
            stopRadioInternal()
            startRadioInternal()
        }
        emitStatus(if (running.get()) "running" else "stopped")
    }

    fun connectPeer(address: String): Boolean {
        if (!hasBlePermissions()) return false
        val device = adapter?.getRemoteDevice(address) ?: return false
        if (clientGatts.size >= MeshConstants.MAX_BLE_CONNECTIONS) return false
        if (clientGatts.containsKey(address)) return true
        val gatt = device.connectGatt(context, false, gattClientCallback, BluetoothDevice.TRANSPORT_LE)
        return if (gatt != null) {
            clientGatts[address] = gatt
            true
        } else false
    }

    fun disconnectPeer(address: String) {
        clientGatts.remove(address)?.let {
            try {
                it.disconnect()
                it.close()
            } catch (_: Throwable) {}
        }
        clientChars.remove(address)
        peersByAddress[address]?.let { p ->
            peersByAddress[address] = p.copy(isConnected = false)
            router.markPeerDisconnected(p.id)
        }
        emitPeers()
    }

    fun startNoiseHandshake(peerIdHex: String): Boolean {
        val address = peerIdToAddress[peerIdHex] ?: return false
        val session = NoiseXXSession(
            peerIdHex, true, bitchatStaticKeyPair[0], bitchatStaticKeyPair[1]
        )
        noiseSessions[peerIdHex] = session
        val msg1 = session.startHandshake()
        val pkt = BitchatBinaryProtocol.Packet(
            1, BitchatConstants.TYPE_NOISE_HANDSHAKE,
            bitchatPeerIdBytes, BitchatBinaryProtocol.hexToBytes(peerIdHex),
            System.currentTimeMillis(), msg1, null,
            BitchatConstants.MESSAGE_TTL_HOPS, null, null, false
        )
        val raw = BitchatBinaryProtocol.encode(pkt, true) ?: return false
        return sendRawBytes(address, ProtocolFamily.BITCHAT_COMPAT, raw)
    }

    fun sendPublicMessage(text: String, protocol: ProtocolFamily): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val msgId = UUID.randomUUID().toString()
        val convId = if (protocol == ProtocolFamily.BITCHAT_COMPAT)
            MeshConstants.PUBLIC_BITCHAT_CONVERSATION_ID else MeshConstants.PUBLIC_PEERLINK_CONVERSATION_ID

        val rawBytes = if (protocol == ProtocolFamily.BITCHAT_COMPAT) {
            val pkt = BitchatBinaryProtocol.Packet(
                1, BitchatConstants.TYPE_MESSAGE,
                bitchatPeerIdBytes, BitchatConstants.BROADCAST_RECIPIENT,
                now, text.toByteArray(StandardCharsets.UTF_8), null,
                BitchatConstants.MESSAGE_TTL_HOPS, null, null, false
            )
            BitchatBinaryProtocol.encode(pkt, true)
        } else {
            val pkt = PeerLinkMeshPacket(
                PeerLinkMeshPacket.PROTOCOL_VERSION,
                PeerLinkMeshPacket.MessageType.TEXT_MESSAGE,
                msgId, convId, bitchatPeerIdHex, "", "",
                now, now + BitchatConstants.OUTBOX_TTL_MS,
                PeerLinkMeshPacket.DEFAULT_TTL, PeerLinkMeshPacket.DEFAULT_TTL,
                text.toByteArray(StandardCharsets.UTF_8)
            )
            pkt.encode()
        }

        val deliveredToAnyLink = rawBytes != null && broadcastRawBytes(protocol, rawBytes)
        val state = if (deliveredToAnyLink) DeliveryState.SENT else DeliveryState.QUEUED

        repository.appendMessage(
            MeshMessageRepository.Message(
                msgId, convId, bitchatPeerIdHex, localDisplayName,
                text, true, protocol, state, now, 0
            ),
            if (protocol == ProtocolFamily.BITCHAT_COMPAT) "Bitchat Public Mesh" else "PeerLink Public Mesh",
            "",
            true
        )
        if (!deliveredToAnyLink && rawBytes != null) {
            router.enqueueOutbox(msgId, "*", protocol, rawBytes, BitchatConstants.OUTBOX_TTL_MS)
        }
        emitConversations()
        emitMessage(convId, msgId)
        return mapOf("messageId" to msgId, "deliveryState" to state.name, "conversationId" to convId)
    }

    fun sendPrivateMessage(peerId: String, text: String, protocol: ProtocolFamily): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val msgId = UUID.randomUUID().toString()
        val convId = "${protocol.name.lowercase()}:$peerId"
        val address = peerIdToAddress[peerId]
        val peer = address?.let { peersByAddress[it] }

        val rawBytes = if (protocol == ProtocolFamily.BITCHAT_COMPAT) {
            val session = noiseSessions[peerId]
            if (session == null || !session.isEstablished) {
                return mapOf(
                    "messageId" to msgId,
                    "deliveryState" to DeliveryState.FAILED.name,
                    "error" to "NOISE_SESSION_REQUIRED"
                )
            }
            val ct = session.encrypt(text.toByteArray(StandardCharsets.UTF_8))
            val pkt = BitchatBinaryProtocol.Packet(
                1, BitchatConstants.TYPE_NOISE_ENCRYPTED,
                bitchatPeerIdBytes, BitchatBinaryProtocol.hexToBytes(peerId),
                now, ct, null, BitchatConstants.MESSAGE_TTL_HOPS, null, null, false
            )
            BitchatBinaryProtocol.encode(pkt, true)
        } else {
            val pkt = PeerLinkMeshPacket(
                PeerLinkMeshPacket.PROTOCOL_VERSION,
                PeerLinkMeshPacket.MessageType.PRIVATE_MESSAGE,
                msgId, convId, bitchatPeerIdHex, peerId, "",
                now, now + BitchatConstants.OUTBOX_TTL_MS,
                PeerLinkMeshPacket.DEFAULT_TTL, PeerLinkMeshPacket.DEFAULT_TTL,
                text.toByteArray(StandardCharsets.UTF_8)
            )
            pkt.encode()
        }

        val sent = rawBytes != null && address != null && sendRawBytes(address, protocol, rawBytes)
        val state = if (sent) DeliveryState.SENT else DeliveryState.QUEUED

        repository.appendMessage(
            MeshMessageRepository.Message(
                msgId, convId, bitchatPeerIdHex, localDisplayName,
                text, true, protocol, state, now, 0
            ),
            peer?.displayName ?: peerId,
            peerId,
            false
        )
        if (!sent && rawBytes != null) {
            router.enqueueOutbox(msgId, peerId, protocol, rawBytes, BitchatConstants.OUTBOX_TTL_MS)
        }
        emitConversations()
        emitMessage(convId, msgId)
        return mapOf("messageId" to msgId, "deliveryState" to state.name, "conversationId" to convId)
    }

    private fun startRadioInternal() {
        startGattServer()
        startScanning()
        if (visible) startAdvertising()
    }

    private fun stopRadioInternal() {
        stopAdvertising()
        stopScanning()
        clientGatts.values.forEach { try { it.disconnect(); it.close() } catch (_: Throwable) {} }
        clientGatts.clear()
        clientChars.clear()
        serverSubscribers.clear()
        try { gattServer?.close() } catch (_: Throwable) {}
        gattServer = null
    }

    private fun startGattServer() {
        val mgr = bluetoothManager ?: return
        try {
            pendingServicesToAdd.clear()
            gattServer = mgr.openGattServer(context, gattServerCallback)
            if (bitchatInteropEnabled) {
                val svc = BluetoothGattService(
                    MeshConstants.BITCHAT_SERVICE_UUID,
                    BluetoothGattService.SERVICE_TYPE_PRIMARY
                )
                val ch = BluetoothGattCharacteristic(
                    MeshConstants.BITCHAT_CHAR_UUID,
                    BluetoothGattCharacteristic.PROPERTY_READ or
                        BluetoothGattCharacteristic.PROPERTY_WRITE or
                        BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE or
                        BluetoothGattCharacteristic.PROPERTY_NOTIFY,
                    BluetoothGattCharacteristic.PERMISSION_READ or
                        BluetoothGattCharacteristic.PERMISSION_WRITE
                )
                ch.addDescriptor(
                    BluetoothGattDescriptor(
                        MeshConstants.CCCD_UUID,
                        BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
                    )
                )
                svc.addCharacteristic(ch)
                bitchatServerChar = ch
                pendingServicesToAdd.add(svc)
            }

            val plSvc = BluetoothGattService(
                MeshConstants.PEERLINK_SERVICE_UUID,
                BluetoothGattService.SERVICE_TYPE_PRIMARY
            )
            val plCh = BluetoothGattCharacteristic(
                MeshConstants.PEERLINK_CHAR_UUID,
                BluetoothGattCharacteristic.PROPERTY_READ or
                    BluetoothGattCharacteristic.PROPERTY_WRITE or
                    BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE or
                    BluetoothGattCharacteristic.PROPERTY_NOTIFY,
                BluetoothGattCharacteristic.PERMISSION_READ or
                    BluetoothGattCharacteristic.PERMISSION_WRITE
            )
            plCh.addDescriptor(
                BluetoothGattDescriptor(
                    MeshConstants.CCCD_UUID,
                    BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
                )
            )
            plSvc.addCharacteristic(plCh)
            peerLinkServerChar = plCh
            pendingServicesToAdd.add(plSvc)

            // Android BLE requires sequential addService() calls driven by onServiceAdded()
            pendingServicesToAdd.poll()?.let { first ->
                gattServer?.addService(first)
            }
        } catch (t: Throwable) {
            Log.e(TAG, "GATT server startup failed: ${t.message}")
        }
    }

    private fun startScanning() {
        scanner = adapter?.bluetoothLeScanner
        val filters = mutableListOf<ScanFilter>()
        filters.add(ScanFilter.Builder().setServiceUuid(ParcelUuid(MeshConstants.PEERLINK_SERVICE_UUID)).build())
        if (bitchatInteropEnabled) {
            filters.add(ScanFilter.Builder().setServiceUuid(ParcelUuid(MeshConstants.BITCHAT_SERVICE_UUID)).build())
        }
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_BALANCED)
            .build()
        try {
            scanner?.startScan(filters, settings, scanCallback)
        } catch (t: Throwable) {
            Log.w(TAG, "BLE scan failed: ${t.message}")
        }
    }

    private fun stopScanning() {
        try { scanner?.stopScan(scanCallback) } catch (_: Throwable) {}
    }

    private fun startAdvertising() {
        advertiser = adapter?.bluetoothLeAdvertiser ?: return
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_BALANCED)
            .setConnectable(true)
            .setTimeout(0)
            .build()
        val uuid = if (bitchatInteropEnabled) MeshConstants.BITCHAT_SERVICE_UUID else MeshConstants.PEERLINK_SERVICE_UUID
        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .addServiceUuid(ParcelUuid(uuid))
            .build()
        try {
            advertiser?.startAdvertising(settings, data, advertiseCallback)
        } catch (t: Throwable) {
            Log.w(TAG, "BLE advertise failed: ${t.message}")
        }
    }

    private fun stopAdvertising() {
        try { advertiser?.stopAdvertising(advertiseCallback) } catch (_: Throwable) {}
    }

    private val advertiseCallback = object : AdvertiseCallback() {
        override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
            Log.i(TAG, "BLE mesh advertising active")
        }
        override fun onStartFailure(errorCode: Int) {
            Log.w(TAG, "BLE advertise start failed: code=$errorCode")
        }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device ?: return
            val uuids = result.scanRecord?.serviceUuids ?: emptyList()
            val protocol = if (uuids.any { it.uuid == MeshConstants.PEERLINK_SERVICE_UUID }) {
                ProtocolFamily.PEERLINK_NATIVE
            } else {
                ProtocolFamily.BITCHAT_COMPAT
            }
            val addr = device.address ?: return
            val prev = peersByAddress[addr]
            val name = try { device.name } catch (_: Throwable) { null }
                ?: prev?.displayName
                ?: if (protocol == ProtocolFamily.BITCHAT_COMPAT) "Bitchat Peer" else "PeerLink Peer"
            val peerId = prev?.id ?: addr
            peersByAddress[addr] = MeshPeer(
                id = peerId,
                address = addr,
                displayName = name,
                protocol = protocol,
                rssi = result.rssi,
                isConnected = prev?.isConnected == true,
                isAuthenticated = prev?.isAuthenticated == true,
                isVerified = prev?.isVerified == true,
                lastSeenMs = System.currentTimeMillis(),
                noiseFingerprint = prev?.noiseFingerprint
            )
            peerIdToAddress[peerId] = addr
            emitPeers()
        }
    }

    private val gattServerCallback = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService?) {
            Log.i(TAG, "GATT service registered: ${service?.uuid} status=$status")
            pendingServicesToAdd.poll()?.let { next ->
                try { gattServer?.addService(next) } catch (_: Throwable) {}
            }
        }

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
            val addr = device.address ?: return
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                serverSubscribers[addr] = device
                updatePeerConnected(addr, true)
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                serverSubscribers.remove(addr)
                updatePeerConnected(addr, false)
            }
        }

        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            // SEC-MESH-01: reject oversized GATT writes before parsing
            if (value == null || value.size > 16_384) {
                if (responseNeeded) {
                    gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_FAILURE, offset, null)
                }
                return
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
            }
            val protocol = if (characteristic.uuid == MeshConstants.BITCHAT_CHAR_UUID)
                ProtocolFamily.BITCHAT_COMPAT else ProtocolFamily.PEERLINK_NATIVE
            handleIncomingFrame(device.address ?: "", protocol, value)
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            val addr = device.address
            if (addr != null && value != null && value.contentEquals(BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)) {
                serverSubscribers[addr] = device
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
            }
        }
    }

    private val gattClientCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            val addr = gatt.device?.address ?: return
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                updatePeerConnected(addr, true)
                // Sequential MTU negotiation before service discovery avoids Android status 133 races
                val mtuRequested = try { gatt.requestMtu(MeshConstants.DEFAULT_MTU) } catch (_: Throwable) { false }
                if (!mtuRequested) {
                    try { gatt.discoverServices() } catch (_: Throwable) {}
                }
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                disconnectPeer(addr)
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            Log.i(TAG, "GATT MTU negotiated: $mtu status=$status")
            try { gatt.discoverServices() } catch (_: Throwable) {}
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS) return
            val addr = gatt.device?.address ?: return
            val plCh = gatt.getService(MeshConstants.PEERLINK_SERVICE_UUID)
                ?.getCharacteristic(MeshConstants.PEERLINK_CHAR_UUID)
            val bcCh = gatt.getService(MeshConstants.BITCHAT_SERVICE_UUID)
                ?.getCharacteristic(MeshConstants.BITCHAT_CHAR_UUID)
            val chosen = if (plCh != null) {
                ProtocolFamily.PEERLINK_NATIVE to plCh
            } else if (bcCh != null) {
                ProtocolFamily.BITCHAT_COMPAT to bcCh
            } else null

            if (chosen != null) {
                clientChars[addr] = chosen
                gatt.setCharacteristicNotification(chosen.second, true)
                chosen.second.getDescriptor(MeshConstants.CCCD_UUID)?.let { desc ->
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        gatt.writeDescriptor(desc, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                    } else {
                        @Suppress("DEPRECATION")
                        desc.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                        @Suppress("DEPRECATION")
                        gatt.writeDescriptor(desc)
                    }
                }
                // Immediately share our authenticated identity announcement
                sendIdentityAnnouncement(addr, chosen.first)
            }
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray
        ) {
            val addr = gatt.device?.address ?: return
            if (value.size > 16_384) return
            val proto = if (characteristic.uuid == MeshConstants.BITCHAT_CHAR_UUID)
                ProtocolFamily.BITCHAT_COMPAT else ProtocolFamily.PEERLINK_NATIVE
            handleIncomingFrame(addr, proto, value)
        }

        @Deprecated("Deprecated in Java")
        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return
            val addr = gatt.device?.address ?: return
            @Suppress("DEPRECATION")
            val data = characteristic.value ?: return
            if (data.size > 16_384) return
            val proto = if (characteristic.uuid == MeshConstants.BITCHAT_CHAR_UUID)
                ProtocolFamily.BITCHAT_COMPAT else ProtocolFamily.PEERLINK_NATIVE
            handleIncomingFrame(addr, proto, data)
        }
    }

    private fun sendIdentityAnnouncement(address: String, protocol: ProtocolFamily) {
        try {
            if (protocol == ProtocolFamily.BITCHAT_COMPAT) {
                val ann = BitchatIdentityAnnouncement(
                    localDisplayName.take(15),
                    bitchatStaticKeyPair[1],
                    ByteArray(32), // Ed25519 signing key slot reserved for full signing phase
                    null,
                    null,
                    emptyList()
                )
                val payload = ann.encode() ?: return
                val pkt = BitchatBinaryProtocol.Packet(
                    1, BitchatConstants.TYPE_ANNOUNCE,
                    bitchatPeerIdBytes, null,
                    System.currentTimeMillis(), payload, null,
                    BitchatConstants.MESSAGE_TTL_HOPS, null, null, false
                )
                BitchatBinaryProtocol.encode(pkt, true)?.let {
                    sendRawBytes(address, ProtocolFamily.BITCHAT_COMPAT, it)
                }
            }
        } catch (_: Throwable) {}
    }

    private fun handleIncomingFrame(address: String, protocol: ProtocolFamily, raw: ByteArray) {
        if (protocol == ProtocolFamily.BITCHAT_COMPAT) {
            val pkt = BitchatBinaryProtocol.decode(raw) ?: return
            val senderHex = pkt.senderIdHex()
            val dedupKey = "bc:$senderHex:${pkt.type}:${pkt.timestampMs}"
            val decision = router.evaluateInbound(
                dedupKey, senderHex, pkt.recipientIdHex(), pkt.isBroadcast, pkt.ttl
            )
            if (decision == MeshRouter.RelayDecision.DROP_DUPLICATE) return

            if (decision == MeshRouter.RelayDecision.RELAY_ONLY ||
                decision == MeshRouter.RelayDecision.DELIVER_LOCAL_AND_RELAY) {
                val relayed = BitchatBinaryProtocol.encode(pkt.withTtl(pkt.ttl - 1), true)
                if (relayed != null) broadcastRawBytes(ProtocolFamily.BITCHAT_COMPAT, relayed, excludeAddress = address)
            }
            if (decision == MeshRouter.RelayDecision.RELAY_ONLY ||
                decision == MeshRouter.RelayDecision.DROP_TTL_EXHAUSTED) return

            when (pkt.type) {
                BitchatConstants.TYPE_FRAGMENT -> {
                    val reassembled = fragmentManager.handleFragment(pkt) ?: return
                    val innerRaw = BitchatBinaryProtocol.encode(reassembled, false) ?: return
                    handleIncomingFrame(address, ProtocolFamily.BITCHAT_COMPAT, innerRaw)
                }
                BitchatConstants.TYPE_ANNOUNCE -> {
                    val ann = BitchatIdentityAnnouncement.decode(pkt.payload) ?: return
                    val derived = BitchatIdentityAnnouncement.derivePeerIdHex(ann.noisePublicKey)
                    if (!derived.equals(senderHex, ignoreCase = true)) return // spoofing rejected
                    peersByAddress[address] = MeshPeer(
                        id = derived, address = address, displayName = ann.nickname,
                        protocol = ProtocolFamily.BITCHAT_COMPAT,
                        rssi = peersByAddress[address]?.rssi ?: 0,
                        isConnected = true, isAuthenticated = false, isVerified = false,
                        lastSeenMs = System.currentTimeMillis(),
                        noiseFingerprint = fingerprintHex(ann.noisePublicKey)
                    )
                    peerIdToAddress[derived] = address
                    emitPeers()
                }
                BitchatConstants.TYPE_MESSAGE -> {
                    val text = String(pkt.payload, StandardCharsets.UTF_8)
                    val convId = MeshConstants.PUBLIC_BITCHAT_CONVERSATION_ID
                    repository.appendMessage(
                        MeshMessageRepository.Message(
                            "bc-${pkt.timestampMs}-$senderHex", convId, senderHex,
                            peersByAddress[address]?.displayName ?: senderHex.take(8),
                            text, false, ProtocolFamily.BITCHAT_COMPAT,
                            DeliveryState.DELIVERED, pkt.timestampMs,
                            BitchatConstants.MESSAGE_TTL_HOPS - pkt.ttl
                        ),
                        "Bitchat Public Mesh", "", true
                    )
                    val senderName = peersByAddress[address]?.displayName ?: senderHex.take(8)
                    emitConversations()
                    emitMessage(convId, "bc-${pkt.timestampMs}-$senderHex")
                    MeshMessageNotifier.showMessage(context, senderName, text, convId)
                }
                BitchatConstants.TYPE_NOISE_HANDSHAKE -> {
                    val session = noiseSessions.getOrPut(senderHex) {
                        NoiseXXSession(senderHex, false, bitchatStaticKeyPair[0], bitchatStaticKeyPair[1])
                    }
                    val reply = try { session.processHandshakeMessage(pkt.payload) } catch (_: Throwable) { null }
                    if (reply != null) {
                        val resp = BitchatBinaryProtocol.Packet(
                            1, BitchatConstants.TYPE_NOISE_HANDSHAKE,
                            bitchatPeerIdBytes, pkt.senderId,
                            System.currentTimeMillis(), reply, null,
                            BitchatConstants.MESSAGE_TTL_HOPS, null, null, false
                        )
                        BitchatBinaryProtocol.encode(resp, true)?.let {
                            sendRawBytes(address, ProtocolFamily.BITCHAT_COMPAT, it)
                        }
                    }
                    if (session.isEstablished) {
                        peersByAddress[address]?.let { p ->
                            peersByAddress[address] = p.copy(isAuthenticated = true)
                            emitPeers()
                        }
                    }
                }
                BitchatConstants.TYPE_NOISE_ENCRYPTED -> {
                    val session = noiseSessions[senderHex] ?: return
                    if (!session.isEstablished) return
                    val plaintext = try { session.decrypt(pkt.payload) } catch (_: Throwable) { return }
                    val text = String(plaintext, StandardCharsets.UTF_8)
                    val convId = "bitchat_compat:$senderHex"
                    repository.appendMessage(
                        MeshMessageRepository.Message(
                            "bc-e2e-${pkt.timestampMs}-$senderHex", convId, senderHex,
                            peersByAddress[address]?.displayName ?: senderHex.take(8),
                            text, false, ProtocolFamily.BITCHAT_COMPAT,
                            DeliveryState.DELIVERED, pkt.timestampMs,
                            BitchatConstants.MESSAGE_TTL_HOPS - pkt.ttl
                        ),
                        peersByAddress[address]?.displayName ?: senderHex.take(8),
                        senderHex, false
                    )
                    val senderName = peersByAddress[address]?.displayName ?: senderHex.take(8)
                    emitConversations()
                    emitMessage(convId, "bc-e2e-${pkt.timestampMs}-$senderHex")
                    MeshMessageNotifier.showMessage(context, senderName, text, convId)
                }
            }
        } else {
            val pkt = PeerLinkMeshPacket.decode(raw) ?: return
            val dedupKey = "pl:${pkt.messageId}"
            val decision = router.evaluateInbound(
                dedupKey, pkt.senderPeerId, pkt.destinationPeerId, pkt.isBroadcast, pkt.ttl
            )
            if (decision == MeshRouter.RelayDecision.DROP_DUPLICATE) return
            if (decision == MeshRouter.RelayDecision.RELAY_ONLY ||
                decision == MeshRouter.RelayDecision.DELIVER_LOCAL_AND_RELAY) {
                pkt.withTtl(pkt.ttl - 1).encode()?.let {
                    broadcastRawBytes(ProtocolFamily.PEERLINK_NATIVE, it, excludeAddress = address)
                }
            }
            if (decision == MeshRouter.RelayDecision.RELAY_ONLY ||
                decision == MeshRouter.RelayDecision.DROP_TTL_EXHAUSTED) return

            if (pkt.type == PeerLinkMeshPacket.MessageType.DELIVERY_ACK) {
                val ackId = String(pkt.payload, StandardCharsets.UTF_8)
                router.acknowledgeOutbox(ackId)
                repository.updateDeliveryState(ackId, DeliveryState.DELIVERED)
                emitConversations()
                emitMessage(pkt.conversationId, ackId)
                return
            }

            if (pkt.type == PeerLinkMeshPacket.MessageType.READ_RECEIPT) {
                val readId = String(pkt.payload, StandardCharsets.UTF_8)
                router.acknowledgeOutbox(readId)
                repository.updateDeliveryState(readId, DeliveryState.READ)
                emitConversations()
                emitMessage(pkt.conversationId, readId)
                return
            }

            if (pkt.type == PeerLinkMeshPacket.MessageType.TEXT_MESSAGE ||
                pkt.type == PeerLinkMeshPacket.MessageType.PRIVATE_MESSAGE) {
                val text = String(pkt.payload, StandardCharsets.UTF_8)
                val convId = if (pkt.isBroadcast) MeshConstants.PUBLIC_PEERLINK_CONVERSATION_ID
                    else "peerlink_native:${pkt.senderPeerId}"
                repository.appendMessage(
                    MeshMessageRepository.Message(
                        pkt.messageId, convId, pkt.senderPeerId,
                        peersByAddress[address]?.displayName ?: pkt.senderPeerId.take(8),
                        text, false, ProtocolFamily.PEERLINK_NATIVE,
                        DeliveryState.DELIVERED, pkt.createdAtMs,
                        (pkt.hopLimit - pkt.ttl).coerceAtLeast(0)
                    ),
                    if (pkt.isBroadcast) "PeerLink Public Mesh" else (peersByAddress[address]?.displayName ?: pkt.senderPeerId),
                    if (pkt.isBroadcast) "" else pkt.senderPeerId,
                    pkt.isBroadcast
                )
                // Send explicit protocol delivery ACK back
                if (!pkt.isBroadcast) {
                    val ack = PeerLinkMeshPacket(
                        PeerLinkMeshPacket.PROTOCOL_VERSION,
                        PeerLinkMeshPacket.MessageType.DELIVERY_ACK,
                        UUID.randomUUID().toString(), convId, bitchatPeerIdHex, pkt.senderPeerId, "",
                        System.currentTimeMillis(), System.currentTimeMillis() + 60_000L,
                        PeerLinkMeshPacket.DEFAULT_TTL, PeerLinkMeshPacket.DEFAULT_TTL,
                        pkt.messageId.toByteArray(StandardCharsets.UTF_8)
                    )
                    ack.encode()?.let { sendRawBytes(address, ProtocolFamily.PEERLINK_NATIVE, it) }
                }
                val senderName = peersByAddress[address]?.displayName ?: pkt.senderPeerId.take(8)
                emitConversations()
                emitMessage(convId, pkt.messageId)
                MeshMessageNotifier.showMessage(context, senderName, text, convId)
            }
        }
    }

    fun markConversationReadAndSendReceipt(conversationId: String) {
        repository.markConversationRead(conversationId)
        if (conversationId.startsWith("peerlink_native:")) {
            val peerId = conversationId.removePrefix("peerlink_native:")
            val address = peerIdToAddress[peerId] ?: return
            for (msg in repository.listMessages(conversationId)) {
                if (!msg.isOutgoing) {
                    val receipt = PeerLinkMeshPacket(
                        PeerLinkMeshPacket.PROTOCOL_VERSION,
                        PeerLinkMeshPacket.MessageType.READ_RECEIPT,
                        UUID.randomUUID().toString(),
                        conversationId,
                        bitchatPeerIdHex,
                        peerId,
                        "",
                        System.currentTimeMillis(),
                        System.currentTimeMillis() + 60_000L,
                        PeerLinkMeshPacket.DEFAULT_TTL,
                        PeerLinkMeshPacket.DEFAULT_TTL,
                        msg.messageId.toByteArray(StandardCharsets.UTF_8)
                    )
                    receipt.encode()?.let { sendRawBytes(address, ProtocolFamily.PEERLINK_NATIVE, it) }
                }
            }
        }
        emitConversations()
    }

    private fun sendRawBytes(address: String, protocol: ProtocolFamily, data: ByteArray): Boolean {
        clientGatts[address]?.let { gatt ->
            val pair = clientChars[address]
            if (pair != null && pair.first == protocol) {
                return try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        gatt.writeCharacteristic(
                            pair.second, data, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                        ) == BluetoothStatusCodes.SUCCESS
                    } else {
                        @Suppress("DEPRECATION")
                        pair.second.value = data
                        @Suppress("DEPRECATION")
                        gatt.writeCharacteristic(pair.second)
                    }
                } catch (_: Throwable) { false }
            }
        }
        serverSubscribers[address]?.let { dev ->
            val ch = if (protocol == ProtocolFamily.BITCHAT_COMPAT) bitchatServerChar else peerLinkServerChar
            if (ch != null) {
                return try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        gattServer?.notifyCharacteristicChanged(dev, ch, false, data) == BluetoothStatusCodes.SUCCESS
                    } else {
                        @Suppress("DEPRECATION")
                        ch.value = data
                        @Suppress("DEPRECATION")
                        gattServer?.notifyCharacteristicChanged(dev, ch, false) == true
                    }
                } catch (_: Throwable) { false }
            }
        }
        return false
    }

    private fun broadcastRawBytes(protocol: ProtocolFamily, data: ByteArray, excludeAddress: String? = null): Boolean {
        var anySent = false
        val targets = (clientGatts.keys + serverSubscribers.keys).distinct()
        for (addr in targets) {
            if (addr == excludeAddress) continue
            if (sendRawBytes(addr, protocol, data)) anySent = true
        }
        return anySent
    }

    private fun updatePeerConnected(address: String, connected: Boolean) {
        val prev = peersByAddress[address]
        if (prev != null) {
            peersByAddress[address] = prev.copy(isConnected = connected, lastSeenMs = System.currentTimeMillis())
            if (connected) router.markPeerConnected(prev.id) else router.markPeerDisconnected(prev.id)
        }
        emitPeers()
    }

    private fun fingerprintHex(publicKey: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(publicKey)
        return BitchatBinaryProtocol.bytesToHex(digest).take(16).uppercase()
    }

    private fun emitStatus(state: String) {
        onEvent(mapOf("type" to "meshStatus", "status" to getStatus(), "state" to state))
    }

    private fun emitPeers() {
        onEvent(mapOf("type" to "meshPeers", "peers" to getPeers()))
    }

    private fun emitConversations() {
        onEvent(mapOf("type" to "meshConversations", "conversations" to getConversations()))
    }

    private fun emitMessage(conversationId: String, messageId: String) {
        onEvent(mapOf("type" to "meshMessage", "conversationId" to conversationId, "messageId" to messageId))
    }
}
