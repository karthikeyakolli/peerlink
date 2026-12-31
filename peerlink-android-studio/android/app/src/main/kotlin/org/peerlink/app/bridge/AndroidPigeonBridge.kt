package org.peerlink.app.bridge

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.peerlink.core.android.AndroidNodeFacade
import org.peerlink.core.android.AndroidNodeState
import org.peerlink.core.android.AndroidSqliteOperationJournal
import org.peerlink.core.android.discovery.AndroidDiscoveryEngine
import org.peerlink.core.android.discovery.DiscoveredPeerRecord
import org.peerlink.protocol.v1.PeerId

/**
 * Platform bridge connecting Flutter UI to the native Android PeerLink Node.
 */
class AndroidPigeonBridge(
    private val nodeFacade: AndroidNodeFacade,
    private val filePicker: ((MethodChannel.Result, String?) -> Unit)? = null,
    private val directoryPicker: ((MethodChannel.Result) -> Unit)? = null,
    private val permissionRequester: ((List<String>, MethodChannel.Result) -> Unit)? = null,
    private val appStorageDirectoryProvider: (() -> String)? = null,
    private val context: android.content.Context? = null,
    private val pendingShareIntentConsumer: (() -> Map<String, Any>?)? = null
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "org.peerlink/android_node_methods"
        const val EVENT_CHANNEL = "org.peerlink/android_node_events"
        private const val PROGRESS_THROTTLE_MS = 150L
    }

    private var eventSink: EventChannel.EventSink? = null
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val hotspotManager = org.peerlink.core.platform.hotspot.LocalHotspotManager()
    private val activeTransfers = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val lastProgressEmitMs = java.util.concurrent.ConcurrentHashMap<String, Long>()
    private var audioPlayer: android.media.MediaPlayer? = null
    private var audioPlayerPath: String? = null
    private var multicastLock: android.net.wifi.WifiManager.MulticastLock? = null
    private val udpBeaconService = org.peerlink.app.discovery.AndroidUdpBeaconService { id, name, host, port, _ ->
        try {
            val localId = nodeFacade.localPeerId.value
            if (id.isBlank() || id == localId) return@AndroidUdpBeaconService
            val pid = PeerId.newBuilder().setValue(id).build()
            nodeFacade.discoveryEngine.addManualPeer(pid, name, host, port)
        } catch (_: Exception) {}
    }
    private var discoveryListener: AndroidDiscoveryEngine.EngineListener? = null
    private var stateListener: org.peerlink.core.android.AndroidNodeStateMachine.StateChangeListener? = null
    private var lifecycleListener: AndroidNodeFacade.LifecycleEventListener? = null
    private var transferListener: AndroidNodeFacade.TransferEventListener? = null
    private var incomingOfferListener: AndroidNodeFacade.IncomingOfferListener? = null

    fun register(flutterEngine: FlutterEngine) {
        unregister()
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }

        // Listen for discovery events
        val dl = object : AndroidDiscoveryEngine.EngineListener {
            override fun onPeerDiscovered(peer: DiscoveredPeerRecord) {
                sendEvent(mapOf(
                    "type" to "peerDiscovered",
                    "peerId" to peer.peerId.value,
                    "name" to peer.displayName,
                    "host" to peer.hostAddress,
                    "port" to peer.port,
                    "technology" to peer.discoveryTechnology,
                    "technologies" to peer.discoveryTechnologies.toList(),
                    "transports" to peer.supportedTransports,
                    "connectionState" to peer.connectionState.name,
                    "routes" to peer.availableRoutes.map { it.toMap() }
                ))
            }

            override fun onPeerLost(peerId: PeerId) {
                sendEvent(mapOf(
                    "type" to "peerLost",
                    "peerId" to peerId.value
                ))
            }
        }
        discoveryListener = dl
        nodeFacade.discoveryEngine.addListener(dl)

        // Listen for state transitions
        val sl = org.peerlink.core.android.AndroidNodeStateMachine.StateChangeListener { oldState, newState, ctx ->
            sendEvent(mapOf(
                "type" to "nodeStateChanged",
                "oldState" to oldState.name,
                "newState" to newState.name,
                "isForeground" to ctx.isAppInForeground,
                "networkType" to ctx.networkType.name,
                "batteryPercent" to ctx.batteryLevelPercent
            ))
        }
        stateListener = sl
        nodeFacade.stateMachine.addListener(sl)

        // Listen for lifecycle transitions
        val ll = AndroidNodeFacade.LifecycleEventListener { oldState, newState, reason ->
            sendEvent(mapOf(
                "type" to "nodeLifecycleChanged",
                "oldState" to oldState.name,
                "newState" to newState.name,
                "reason" to reason
            ))
        }
        lifecycleListener = ll
        nodeFacade.addLifecycleListener(ll)

        // Listen for transfer progress & keep Foreground Service + Wi-Fi/WakeLock active
        val tl = object : AndroidNodeFacade.TransferEventListener {
            override fun onTransferStarted(transferId: String, remotePeer: PeerId, fileName: String, totalBytes: Long) {
                activeTransfers[transferId] = fileName
                lastProgressEmitMs[transferId] = 0L
                context?.let { ctx ->
                    org.peerlink.app.service.PeerLinkForegroundService.start(ctx, "Transferring $fileName")
                }
                sendEvent(mapOf(
                    "type" to "transferStarted",
                    "transferId" to transferId,
                    "remotePeer" to remotePeer.value,
                    "fileName" to fileName,
                    "totalBytes" to totalBytes
                ))
            }

            override fun onTransferProgress(transferId: String, percent: Int, transferredBytes: Long, totalBytes: Long) {
                val now = System.currentTimeMillis()
                val lastEmit = lastProgressEmitMs[transferId] ?: 0L
                if (percent in 1..99 && (now - lastEmit) < PROGRESS_THROTTLE_MS) {
                    return
                }
                lastProgressEmitMs[transferId] = now
                val label = activeTransfers[transferId] ?: "files"
                context?.let { ctx ->
                    org.peerlink.app.service.PeerLinkForegroundService.updateProgress(ctx, "$label ($percent%)", percent)
                }
                sendEvent(mapOf(
                    "type" to "transferProgress",
                    "transferId" to transferId,
                    "percent" to percent,
                    "transferredBytes" to transferredBytes,
                    "totalBytes" to totalBytes
                ))
            }

            override fun onTransferCompleted(transferId: String, success: Boolean, errorMessage: String?) {
                activeTransfers.remove(transferId)
                lastProgressEmitMs.remove(transferId)
                val ctx = context
                if (ctx != null) {
                    if (activeTransfers.isEmpty()) {
                        org.peerlink.app.service.PeerLinkForegroundService.stop(ctx)
                    }
                    if (success) {
                        try {
                            val pubDl = android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_DOWNLOADS)
                            val peerLinkDir = java.io.File(pubDl, "PeerLink")
                            if (peerLinkDir.exists()) {
                                val files = peerLinkDir.listFiles()
                                if (files != null && files.isNotEmpty()) {
                                    val paths = files.map { it.absolutePath }.toTypedArray()
                                    android.media.MediaScannerConnection.scanFile(ctx, paths, null, null)
                                }
                            }
                        } catch (_: Exception) {}
                    }
                }
                sendEvent(mapOf(
                    "type" to "transferCompleted",
                    "transferId" to transferId,
                    "success" to success,
                    "errorMessage" to (errorMessage ?: "")
                ))
            }
        }
        transferListener = tl
        nodeFacade.addTransferListener(tl)

        // Listen for incoming transfer offers for receiver consent
        val iol = AndroidNodeFacade.IncomingOfferListener { transferId, senderPeer, fileName, totalBytes, itemCount ->
            sendEvent(mapOf(
                "type" to "incomingTransferOffer",
                "transferId" to transferId,
                "senderPeer" to senderPeer.value,
                "fileName" to fileName,
                "totalBytes" to totalBytes,
                "itemCount" to itemCount
            ))
        }
        incomingOfferListener = iol
        nodeFacade.addIncomingOfferListener(iol)

        startUdpBeacon()
    }

    fun unregister() {
        udpBeaconService.stop()
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null

        discoveryListener?.let { nodeFacade.discoveryEngine.removeListener(it) }
        discoveryListener = null
        stateListener?.let { nodeFacade.stateMachine.removeListener(it) }
        stateListener = null
        lifecycleListener?.let { nodeFacade.removeLifecycleListener(it) }
        lifecycleListener = null
        transferListener?.let { nodeFacade.removeTransferListener(it) }
        transferListener = null
        incomingOfferListener?.let { nodeFacade.removeIncomingOfferListener(it) }
        incomingOfferListener = null

        releaseAudioPlayer()
        releaseMulticastLock()
    }

    fun dispose() {
        unregister()
    }

    private fun releaseAudioPlayer() {
        try {
            audioPlayer?.stop()
        } catch (_: Exception) {}
        try {
            audioPlayer?.release()
        } catch (_: Exception) {}
        audioPlayer = null
        audioPlayerPath = null
    }

    private fun releaseMulticastLock() {
        try {
            multicastLock?.let {
                if (it.isHeld) {
                    it.release()
                }
            }
        } catch (_: Exception) {}
        multicastLock = null
    }

    private fun resolveLocalDeviceName(): String {
        return try {
            android.provider.Settings.Global.getString(
                context?.contentResolver,
                android.provider.Settings.Global.DEVICE_NAME
            )?.takeIf { it.isNotBlank() } ?: (android.os.Build.MODEL ?: "Android Device")
        } catch (_: Exception) {
            android.os.Build.MODEL ?: "Android Device"
        }
    }

    private fun startUdpBeacon() {
        try {
            val peerId = nodeFacade.keystoreManager.peerId.value
            val port = nodeFacade.listeningPort.takeIf { it > 0 } ?: 8765
            udpBeaconService.start(
                localPeerId = peerId,
                displayName = resolveLocalDeviceName(),
                tcpPort = port
            )
        } catch (_: Exception) {}
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getNodeState" -> {
                result.success(nodeFacade.currentState.name)
            }
            "getLifecycleState" -> {
                result.success(nodeFacade.lifecycleState.name)
            }
            "getNodeCapabilities" -> {
                result.success(nodeFacade.nodeCapabilities.toMap())
            }
            "startNode" -> {
                try {
                    nodeFacade.start()
                    result.success(nodeFacade.lifecycleState.name)
                } catch (e: Exception) {
                    result.error("START_FAILED", e.message, null)
                }
            }
            "stopNode" -> {
                try {
                    nodeFacade.stop()
                    result.success(nodeFacade.lifecycleState.name)
                } catch (e: Exception) {
                    result.error("STOP_FAILED", e.message, null)
                }
            }
            "getLocalPeerId" -> {
                result.success(nodeFacade.localPeerId.value)
            }
            "getFingerprint" -> {
                result.success(nodeFacade.keystoreManager.fingerprintHex)
            }
            "getSecurityLevel" -> {
                result.success(nodeFacade.keystoreManager.securityLevelDescription)
            }
            "initiateSend" -> {
                val rawTarget = (call.argument<String>("targetPeerId") ?: "").trim()
                val uris = call.argument<List<String>>("contentUris") ?: emptyList()
                try {
                    var targetPeerStr = rawTarget
                    if (targetPeerStr.startsWith("{") && targetPeerStr.contains("\"peerId\"")) {
                        val idMatch = java.util.regex.Pattern.compile("\"peerId\"\\s*:\\s*\"([^\"]+)\"").matcher(targetPeerStr)
                        if (idMatch.find()) {
                            val parsedPeerId = idMatch.group(1) ?: ""
                            if (parsedPeerId.isNotBlank()) {
                                targetPeerStr = parsedPeerId
                                val nameMatch = java.util.regex.Pattern.compile("\"name\"\\s*:\\s*\"([^\"]+)\"").matcher(rawTarget)
                                val parsedName = if (nameMatch.find()) nameMatch.group(1)?.takeIf { it.isNotBlank() } ?: parsedPeerId else parsedPeerId
                                val hintMatch = java.util.regex.Pattern.compile("\"hints\"\\s*:\\s*\\[\\s*\"([^\"]+)\"").matcher(rawTarget)
                                val hostFieldMatch = java.util.regex.Pattern.compile("\"host\"\\s*:\\s*\"([^\"]+)\"").matcher(rawTarget)
                                val portFieldMatch = java.util.regex.Pattern.compile("\"port\"\\s*:\\s*(\\d+)").matcher(rawTarget)

                                var host = if (hostFieldMatch.find()) hostFieldMatch.group(1) else null
                                var port = if (portFieldMatch.find()) portFieldMatch.group(1)?.toIntOrNull() ?: 8765 else 8765
                                if (host.isNullOrBlank() && hintMatch.find()) {
                                    val hint = hintMatch.group(1) ?: ""
                                    if (hint.contains(":")) {
                                        val parts = hint.split(":", limit = 2)
                                        host = parts[0].trim()
                                        port = parts[1].trim().toIntOrNull() ?: port
                                    } else {
                                        host = hint.trim()
                                    }
                                }
                                if (!host.isNullOrBlank()) {
                                    val parsedPid = PeerId.newBuilder().setValue(parsedPeerId).build()
                                    nodeFacade.discoveryEngine.addManualPeer(parsedPid, parsedName, host, port)
                                }
                            }
                        }
                    }
                    val peerId = PeerId.newBuilder().setValue(targetPeerStr).build()
                    val transferId = nodeFacade.initiateSend(peerId, uris)
                    result.success(transferId)
                } catch (e: Exception) {
                    result.error("TRANSFER_ERROR", e.message, null)
                }
            }
            "cancelTransfer" -> {
                val transferId = (call.argument<String>("transferId") ?: "").trim()
                val reason = (call.argument<String>("reason") ?: "Cancelled by user").trim()
                if (transferId.isEmpty()) {
                    result.success(false)
                } else {
                    try {
                        val cancelled = nodeFacade.cancelTransfer(transferId, reason)
                        result.success(cancelled)
                    } catch (e: Exception) {
                        result.error("CANCEL_ERROR", e.message, null)
                    }
                }
            }
            "confirmPairing" -> {
                val sessionId = call.argument<String>("sessionId") ?: ""
                val accept = call.argument<Boolean>("accept") ?: false
                val res = nodeFacade.confirmPairing(sessionId, accept)
                result.success(res)
            }
            "respondIncomingTransfer" -> {
                val transferId = call.argument<String>("transferId") ?: ""
                val accept = call.argument<Boolean>("accept") ?: false
                val res = nodeFacade.respondIncomingTransfer(transferId, accept)
                result.success(res)
            }
            "syncClipboard" -> {
                try {
                    val itemOpt = nodeFacade.syncClipboardOutbound()
                    if (itemOpt.isPresent) {
                        result.success(itemOpt.get().itemId)
                    } else {
                        result.success(null)
                    }
                } catch (e: Exception) {
                    result.error("CLIPBOARD_ERROR", e.message, null)
                }
            }
            "pickContentUris" -> {
                val category = call.argument<String>("category")
                if (filePicker != null) {
                    filePicker.invoke(result, category)
                } else {
                    result.success(emptyList<String>())
                }
            }
            "pickDirectoryUri" -> {
                if (directoryPicker != null) {
                    directoryPicker.invoke(result)
                } else {
                    result.success(null)
                }
            }
            "getAppStorageDirectory" -> {
                val dir = appStorageDirectoryProvider?.invoke()
                    ?: (nodeFacade.destinationRoot?.parent?.toAbsolutePath()?.toString() ?: "")
                result.success(dir)
            }
            "getReceivedDirectory" -> {
                val dir = nodeFacade.destinationRoot?.toAbsolutePath()?.toString() ?: ""
                result.success(dir)
            }
            "checkPermissions" -> {
                val ctx = nodeFacade.currentContext
                val isBtGranted = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                    try {
                        context?.checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) == android.content.pm.PackageManager.PERMISSION_GRANTED
                    } catch (_: Exception) { true }
                } else {
                    true
                }
                val isMicGranted = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.M) {
                    try {
                        context?.checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) == android.content.pm.PackageManager.PERMISSION_GRANTED
                    } catch (_: Exception) { true }
                } else {
                    true
                }
                result.success(mapOf(
                    "storage" to ctx.isStoragePermissionGranted,
                    "notifications" to ctx.isNotificationPermissionGranted,
                    "nearbyDevices" to ctx.isNearbyDevicesPermissionGranted,
                    "localNetwork" to ctx.isLocalNetworkPermissionGranted,
                    "camera" to ctx.isCameraPermissionGranted,
                    "bluetooth" to isBtGranted,
                    "microphone" to isMicGranted
                ))
            }
            "checkHardwareStates" -> {
                val appCtx = context?.applicationContext ?: context
                val wm = appCtx?.getSystemService(android.content.Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
                val isWifiOn = try { wm?.isWifiEnabled == true } catch (_: Exception) { true }

                val bm = appCtx?.getSystemService(android.content.Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager
                val isBtOn = try { bm?.adapter?.isEnabled == true } catch (_: Exception) { false }

                val lm = appCtx?.getSystemService(android.content.Context.LOCATION_SERVICE) as? android.location.LocationManager
                val isLocOn = try {
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                        lm?.isLocationEnabled == true
                    } else {
                        lm?.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER) == true ||
                        lm?.isProviderEnabled(android.location.LocationManager.NETWORK_PROVIDER) == true
                    }
                } catch (_: Exception) { true }

                val cm = appCtx?.getSystemService(android.content.Context.CAMERA_SERVICE) as? android.hardware.camera2.CameraManager
                val isCamAvail = try { cm?.cameraIdList?.isNotEmpty() == true } catch (_: Exception) { true }

                val isHotspotOn = try { hotspotManager.isHotspotActive() } catch (_: Exception) { false }

                result.success(mapOf(
                    "wifiEnabled" to isWifiOn,
                    "bluetoothEnabled" to isBtOn,
                    "locationEnabled" to isLocOn,
                    "cameraAvailable" to isCamAvail,
                    "hotspotActive" to isHotspotOn
                ))
            }
            "requestEnableHardware" -> {
                val hardware = call.argument<String>("hardware") ?: ""
                val act = context as? android.app.Activity
                when (hardware) {
                    "bluetooth" -> {
                        try {
                            val enableBtIntent = android.content.Intent(android.bluetooth.BluetoothAdapter.ACTION_REQUEST_ENABLE).apply {
                                flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            act?.startActivity(enableBtIntent) ?: context?.startActivity(enableBtIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            try {
                                val settingsIntent = android.content.Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS).apply {
                                    flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                                context?.startActivity(settingsIntent)
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "wifi" -> {
                        try {
                            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                                val panelIntent = android.content.Intent(android.provider.Settings.Panel.ACTION_WIFI).apply {
                                    flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                                act?.startActivity(panelIntent) ?: context?.startActivity(panelIntent)
                            } else {
                                val wm = (context?.applicationContext ?: context)?.getSystemService(android.content.Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
                                @Suppress("DEPRECATION")
                                wm?.isWifiEnabled = true
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            try {
                                val wifiSettingsIntent = android.content.Intent(android.provider.Settings.ACTION_WIFI_SETTINGS).apply {
                                    flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                                context?.startActivity(wifiSettingsIntent)
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "location" -> {
                        try {
                            val locIntent = android.content.Intent(android.provider.Settings.ACTION_LOCATION_SOURCE_SETTINGS).apply {
                                flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            context?.startActivity(locIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "camera", "appSettings" -> {
                        try {
                            val appSettingsIntent = android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = android.net.Uri.fromParts("package", context?.packageName ?: "", null)
                                flags = android.content.Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            context?.startActivity(appSettingsIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.success(false)
                }
            }
            "requestPermissions" -> {
                val requested = call.argument<List<String>>("permissions") ?: emptyList()
                if (permissionRequester != null) {
                    permissionRequester.invoke(requested, result)
                } else {
                    result.success(emptyMap<String, Boolean>())
                }
            }
            "getDiscoveredPeers" -> {
                try {
                    val peers = nodeFacade.discoveryEngine.discoveredPeers.map { it.toMap() }
                    result.success(peers)
                } catch (e: Exception) {
                    result.error("DISCOVERY_ERROR", e.message, null)
                }
            }
            "addManualPeer" -> {
                try {
                    val peerIdStr = call.argument<String>("peerId") ?: ""
                    val name = call.argument<String>("name") ?: ""
                    val host = call.argument<String>("host") ?: ""
                    val port = call.argument<Int>("port") ?: 8765
                    val peerId = PeerId.newBuilder().setValue(peerIdStr).build()
                    val record = nodeFacade.discoveryEngine.addManualPeer(peerId, name, host, port)
                    result.success(record.toMap())
                } catch (e: Exception) {
                    result.error("MANUAL_PEER_ERROR", e.message, null)
                }
            }
            "refreshDiscovery" -> {
                try {
                    // Acquire a single MulticastLock so Android/HyperOS delivers mDNS discovery packets without leaking
                    try {
                        val wm = context?.applicationContext?.getSystemService(android.content.Context.WIFI_SERVICE) as? android.net.wifi.WifiManager
                        if (wm != null) {
                            val lock = multicastLock ?: wm.createMulticastLock("peerlink_mdns_lock").apply {
                                setReferenceCounted(false)
                            }.also { multicastLock = it }
                            if (!lock.isHeld) lock.acquire()
                        }
                    } catch (_: Exception) {}

                    // Expire only truly stale peers (> 60s) and cleanly restart discovery + advertising
                    nodeFacade.discoveryEngine.sweepStalePeers(60_000L)
                    nodeFacade.discoveryEngine.stopAll()
                    nodeFacade.discoveryEngine.startAll()
                    val deviceName = resolveLocalDeviceName()
                    val port = nodeFacade.listeningPort.takeIf { it > 0 } ?: 8765
                    nodeFacade.discoveryEngine.startAdvertisingAll(
                        nodeFacade.keystoreManager.peerId,
                        deviceName,
                        port
                    )
                    udpBeaconService.start(
                        localPeerId = nodeFacade.keystoreManager.peerId.value,
                        displayName = deviceName,
                        tcpPort = port
                    )
                    result.success(true)
                } catch (e: Exception) {
                    result.error("REFRESH_ERROR", e.message, null)
                }
            }
            "setReceiverConsentMode" -> {
                val modeStr = call.argument<String>("mode") ?: "AUTO_ACCEPT_PAIRED_TRUSTED"
                try {
                    val mode = org.peerlink.core.transfer.TransferSessionReceiver.ReceiverConsentMode.valueOf(modeStr)
                    nodeFacade.setReceiverConsentMode(mode)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INVALID_MODE", e.message, null)
                }
            }
            "addTrustedPeer" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                val fingerprint = call.argument<String>("fingerprint") ?: ""
                val host = call.argument<String>("host") ?: ""
                val port = call.argument<Int>("port") ?: 8765
                val name = call.argument<String>("name") ?: (if (host.isNotBlank()) host else peerId)
                val rawPubKey = call.argument<Any>("publicKey")
                val publicKeyBytes: ByteArray? = when (rawPubKey) {
                    is ByteArray -> rawPubKey
                    is List<*> -> ByteArray(rawPubKey.size) { idx -> (rawPubKey[idx] as? Number)?.toByte() ?: 0 }
                    is String -> try {
                        if (rawPubKey.isBlank()) null else android.util.Base64.decode(rawPubKey, android.util.Base64.DEFAULT)
                    } catch (_: IllegalArgumentException) { null }
                    else -> null
                }
                if (publicKeyBytes == null || publicKeyBytes.isEmpty()) {
                    result.error("INVALID_PUBLIC_KEY", "A non-empty public key is required to trust a peer", null)
                    return
                }
                try {
                    if (host.isNotBlank()) {
                        val pid = PeerId.newBuilder().setValue(peerId).build()
                        nodeFacade.discoveryEngine.addManualPeer(pid, name, host, port)
                    }
                    nodeFacade.trustStore.addTrustedPeer(peerId, fingerprint, publicKeyBytes)
                    context?.let { ctx ->
                        org.peerlink.app.share.DirectShareManager.updateShareTargetsFromTrustStore(ctx, nodeFacade.trustStore)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("TRUST_ERROR", e.message, null)
                }
            }
            "revokeTrustedPeer" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                try {
                    nodeFacade.trustStore.revokeTrust(peerId)
                    context?.let { ctx ->
                        org.peerlink.app.share.DirectShareManager.updateShareTargetsFromTrustStore(ctx, nodeFacade.trustStore)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("REVOKE_ERROR", e.message, null)
                }
            }
            "isPeerTrusted" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                result.success(nodeFacade.trustStore.isTrusted(peerId))
            }
            "isPeerRevoked" -> {
                val peerId = call.argument<String>("peerId") ?: ""
                result.success(nodeFacade.trustStore.isRevoked(peerId))
            }
            "getJournalOperations" -> {
                try {
                    val journal = nodeFacade.operationJournal
                    if (journal is AndroidSqliteOperationJournal) {
                        result.success(journal.listAllOperationsDetailed())
                    } else {
                        result.success(emptyList<Map<String, Any>>())
                    }
                } catch (e: Exception) {
                    result.error("JOURNAL_ERROR", e.message, null)
                }
            }
            "startLocalHotspot" -> {
                try {
                    val profile = hotspotManager.startHotspot()
                    result.success(mapOf(
                        "ssid" to profile.ssid(),
                        "passphrase" to profile.passphrase(),
                        "gatewayIp" to profile.gatewayIp(),
                        "listenPort" to profile.listenPort(),
                        "wifiQr" to profile.toWifiQrPayload(),
                        "peerlinkUri" to profile.toPeerLinkConnectionUri()
                    ))
                } catch (e: Exception) {
                    result.error("HOTSPOT_ERROR", e.message, null)
                }
            }
            "stopLocalHotspot" -> {
                try {
                    hotspotManager.stopHotspot()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("HOTSPOT_ERROR", e.message, null)
                }
            }
            "isHotspotActive" -> {
                result.success(hotspotManager.isHotspotActive)
            }
            "openFile" -> {
                val path = call.argument<String>("path") ?: ""
                if (context != null && path.isNotBlank()) {
                    try {
                        val file = java.io.File(path)
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "File does not exist: $path", null)
                            return
                        }
                        val ext = file.extension.lowercase()
                        val mimeType = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
                        val contentUri = androidx.core.content.FileProvider.getUriForFile(
                            context,
                            "${context.packageName}.fileprovider",
                            file
                        )
                        val intent = android.content.Intent(android.content.Intent.ACTION_VIEW).apply {
                            setDataAndType(contentUri, mimeType)
                            addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        val chooser = android.content.Intent.createChooser(intent, "Open file with...").apply {
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_FAILED", e.message, null)
                    }
                } else {
                    result.error("INVALID_CONTEXT", "Context or path invalid", null)
                }
            }
            "revealInFolder" -> {
                val path = call.argument<String>("path") ?: ""
                if (context != null) {
                    try {
                        val file = if (path.isNotBlank()) java.io.File(path) else null
                        val targetDir = if (file != null && file.isDirectory) file else file?.parentFile
                        if (targetDir != null && targetDir.exists()) {
                            try {
                                val contentUri = androidx.core.content.FileProvider.getUriForFile(
                                    context,
                                    "${context.packageName}.fileprovider",
                                    targetDir
                                )
                                val intent = android.content.Intent(android.content.Intent.ACTION_VIEW).apply {
                                    setDataAndType(contentUri, "resource/folder")
                                    addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                context.startActivity(intent)
                                result.success(true)
                                return
                            } catch (_: Exception) {}
                        }
                        val dlIntent = android.content.Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS).apply {
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(dlIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("REVEAL_FAILED", e.message, null)
                    }
                } else {
                    result.error("INVALID_CONTEXT", "Context is null", null)
                }
            }
            "shareFile" -> {
                val path = call.argument<String>("path") ?: ""
                if (context != null && path.isNotBlank()) {
                    try {
                        val file = java.io.File(path)
                        if (!file.exists()) {
                            result.error("FILE_NOT_FOUND", "File does not exist: $path", null)
                            return
                        }
                        val ext = file.extension.lowercase()
                        val mimeType = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
                        val contentUri = androidx.core.content.FileProvider.getUriForFile(
                            context,
                            "${context.packageName}.fileprovider",
                            file
                        )
                        val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                            type = mimeType
                            putExtra(android.content.Intent.EXTRA_STREAM, contentUri)
                            addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        val chooser = android.content.Intent.createChooser(intent, "Share file via...").apply {
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.message, null)
                    }
                } else {
                    result.error("INVALID_CONTEXT", "Context or path invalid", null)
                }
            }
            "scanMediaFile" -> {
                val path = call.argument<String>("path") ?: ""
                if (context != null && path.isNotBlank()) {
                    android.media.MediaScannerConnection.scanFile(
                        context,
                        arrayOf(path),
                        null
                    ) { scannedPath, uri ->
                        android.util.Log.i("PeerLink", "MediaScanner indexed: $scannedPath -> $uri")
                    }
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "getStorageSpaceInfo" -> {
                try {
                    val dataDir = android.os.Environment.getDataDirectory()
                    val total = dataDir.totalSpace
                    val free = dataDir.freeSpace
                    result.success(mapOf(
                        "totalBytes" to total,
                        "freeBytes" to free,
                        "usedBytes" to (total - free)
                    ))
                } catch (e: Exception) {
                    result.success(mapOf(
                        "totalBytes" to 0L,
                        "freeBytes" to 0L,
                        "usedBytes" to 0L
                    ))
                }
            }
            "resolveContentUriToCacheFile" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                val ctx = context
                if (ctx == null || uriStr.isEmpty() || !uriStr.startsWith("content://")) {
                    result.success(null)
                    return
                }
                Thread {
                    try {
                        val uri = android.net.Uri.parse(uriStr)
                        var displayName = "shared_file"
                        ctx.contentResolver.query(
                            uri,
                            arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                            null,
                            null,
                            null
                        )?.use { cursor ->
                            if (cursor.moveToFirst()) {
                                val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                                if (idx >= 0) {
                                    val candidate = cursor.getString(idx)
                                    if (!candidate.isNullOrBlank()) {
                                        displayName = candidate
                                    }
                                }
                            }
                        }
                        val safeName = displayName.replace(Regex("[\\\\/:*?\"<>|]"), "_")
                        val cacheDir = java.io.File(ctx.cacheDir, "web_beam_cache")
                        if (!cacheDir.exists()) cacheDir.mkdirs()
                        val outFile = java.io.File(cacheDir, "${System.currentTimeMillis()}_$safeName")
                        ctx.contentResolver.openInputStream(uri)?.use { input ->
                            java.io.FileOutputStream(outFile).use { output ->
                                input.copyTo(output, 65536)
                            }
                        } ?: throw java.io.IOException("Unable to open input stream for URI")
                        mainHandler.post {
                            result.success(mapOf(
                                "path" to outFile.absolutePath,
                                "name" to safeName,
                                "sizeBytes" to outFile.length()
                            ))
                        }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.success(null)
                        }
                    }
                }.start()
            }
            "hasAllFilesAccess" -> {
                val granted = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
                    android.os.Environment.isExternalStorageManager()
                } else {
                    true
                }
                result.success(granted)
            }
            "requestAllFilesAccess" -> {
                val ctx = context
                if (ctx == null) {
                    result.success(false)
                    return
                }
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
                    try {
                        val intent = android.content.Intent(
                            android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            android.net.Uri.parse("package:${ctx.packageName}")
                        ).apply {
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        ctx.startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val fallback = android.content.Intent(
                                android.provider.Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION
                            ).apply {
                                addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            ctx.startActivity(fallback)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                } else {
                    result.success(true)
                }
            }
            "consumePendingShareIntent" -> {
                result.success(pendingShareIntentConsumer?.invoke())
            }
            "audioPlay" -> {
                val path = call.argument<String>("path") ?: ""
                val ctx = context
                if (ctx == null || path.isBlank()) {
                    result.success(mapOf("playing" to false, "error" to "Invalid audio path"))
                    return
                }
                try {
                    if (audioPlayer != null && audioPlayerPath == path) {
                        audioPlayer?.start()
                        result.success(mapOf(
                            "playing" to (audioPlayer?.isPlaying == true),
                            "positionMs" to (audioPlayer?.currentPosition ?: 0),
                            "durationMs" to (audioPlayer?.duration ?: 0)
                        ))
                    } else {
                        releaseAudioPlayer()
                        val replied = java.util.concurrent.atomic.AtomicBoolean(false)
                        val mp = android.media.MediaPlayer()
                        mp.setOnPreparedListener { player ->
                            try {
                                player.start()
                                if (replied.compareAndSet(false, true)) {
                                    mainHandler.post {
                                        result.success(mapOf(
                                            "playing" to player.isPlaying,
                                            "positionMs" to player.currentPosition,
                                            "durationMs" to player.duration
                                        ))
                                    }
                                }
                            } catch (e: Exception) {
                                releaseAudioPlayer()
                                if (replied.compareAndSet(false, true)) {
                                    mainHandler.post {
                                        result.success(mapOf("playing" to false, "error" to (e.message ?: "Playback error")))
                                    }
                                }
                            }
                        }
                        mp.setOnCompletionListener { player ->
                            try {
                                if (audioPlayer === player) {
                                    player.seekTo(0)
                                }
                            } catch (_: Exception) {}
                        }
                        mp.setOnErrorListener { player, what, extra ->
                            if (audioPlayer === player) {
                                releaseAudioPlayer()
                            } else {
                                try { player.release() } catch (_: Exception) {}
                            }
                            if (replied.compareAndSet(false, true)) {
                                mainHandler.post {
                                    result.success(mapOf("playing" to false, "error" to "MediaPlayer error ($what/$extra)"))
                                }
                            }
                            true
                        }
                        if (path.startsWith("content://")) {
                            mp.setDataSource(ctx, android.net.Uri.parse(path))
                        } else {
                            mp.setDataSource(path)
                        }
                        audioPlayer = mp
                        audioPlayerPath = path
                        mp.prepareAsync()
                    }
                } catch (e: Exception) {
                    releaseAudioPlayer()
                    result.success(mapOf("playing" to false, "error" to (e.message ?: "Playback error")))
                }
            }
            "audioPause" -> {
                try {
                    if (audioPlayer?.isPlaying == true) audioPlayer?.pause()
                    result.success(mapOf(
                        "playing" to false,
                        "positionMs" to (audioPlayer?.currentPosition ?: 0),
                        "durationMs" to (audioPlayer?.duration ?: 0)
                    ))
                } catch (_: Exception) {
                    result.success(mapOf("playing" to false, "positionMs" to 0, "durationMs" to 0))
                }
            }
            "audioSeek" -> {
                val posMs = call.argument<Int>("positionMs") ?: 0
                try {
                    audioPlayer?.seekTo(posMs.coerceAtLeast(0))
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
            "audioStop" -> {
                releaseAudioPlayer()
                result.success(true)
            }
            "audioGetStatus" -> {
                try {
                    val mp = audioPlayer
                    result.success(mapOf(
                        "playing" to (mp?.isPlaying == true),
                        "positionMs" to (mp?.currentPosition ?: 0),
                        "durationMs" to (mp?.duration ?: 0),
                        "path" to (audioPlayerPath ?: "")
                    ))
                } catch (_: Exception) {
                    result.success(mapOf("playing" to false, "positionMs" to 0, "durationMs" to 0, "path" to ""))
                }
            }
            "getPdfPageCount" -> {
                val path = call.argument<String>("path") ?: ""
                if (path.isBlank()) {
                    result.success(0)
                    return
                }
                Thread {
                    var count = 0
                    try {
                        val pfd = android.os.ParcelFileDescriptor.open(
                            java.io.File(path),
                            android.os.ParcelFileDescriptor.MODE_READ_ONLY
                        )
                        pfd.use { fd ->
                            android.graphics.pdf.PdfRenderer(fd).use { renderer ->
                                count = renderer.pageCount
                            }
                        }
                    } catch (_: Exception) {}
                    mainHandler.post { result.success(count) }
                }.start()
            }
            "renderPdfPage" -> {
                val path = call.argument<String>("path") ?: ""
                val pageIndex = call.argument<Int>("pageIndex") ?: 0
                val targetWidth = (call.argument<Int>("width") ?: 900).coerceIn(240, 1800)
                if (path.isBlank()) {
                    result.success(null)
                    return
                }
                Thread {
                    var pngBytes: ByteArray? = null
                    try {
                        val pfd = android.os.ParcelFileDescriptor.open(
                            java.io.File(path),
                            android.os.ParcelFileDescriptor.MODE_READ_ONLY
                        )
                        pfd.use { fd ->
                            android.graphics.pdf.PdfRenderer(fd).use { renderer ->
                                if (pageIndex in 0 until renderer.pageCount) {
                                    renderer.openPage(pageIndex).use { page ->
                                        val scale = targetWidth.toFloat() / page.width.coerceAtLeast(1).toFloat()
                                        val h = (page.height * scale).toInt().coerceIn(240, 2400)
                                        val bmp = android.graphics.Bitmap.createBitmap(
                                            targetWidth, h, android.graphics.Bitmap.Config.ARGB_8888
                                        )
                                        bmp.eraseColor(android.graphics.Color.WHITE)
                                        page.render(bmp, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                        val baos = java.io.ByteArrayOutputStream()
                                        bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 92, baos)
                                        bmp.recycle()
                                        pngBytes = baos.toByteArray()
                                    }
                                }
                            }
                        }
                    } catch (_: Exception) {}
                    mainHandler.post { result.success(pngBytes) }
                }.start()
            }
            "getVideoThumbnail" -> {
                val path = call.argument<String>("path") ?: ""
                if (path.isBlank()) {
                    result.success(null)
                    return
                }
                Thread {
                    var jpgBytes: ByteArray? = null
                    val retriever = android.media.MediaMetadataRetriever()
                    try {
                        if (path.startsWith("content://") && context != null) {
                            retriever.setDataSource(context, android.net.Uri.parse(path))
                        } else {
                            retriever.setDataSource(path)
                        }
                        val frame = retriever.getFrameAtTime(1_000_000L, android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                            ?: retriever.frameAtTime
                        if (frame != null) {
                            val baos = java.io.ByteArrayOutputStream()
                            frame.compress(android.graphics.Bitmap.CompressFormat.JPEG, 78, baos)
                            frame.recycle()
                            jpgBytes = baos.toByteArray()
                        }
                    } catch (_: Exception) {
                    } finally {
                        try { retriever.release() } catch (_: Exception) {}
                    }
                    mainHandler.post { result.success(jpgBytes) }
                }.start()
            }
            "queryDeviceMediaByCategory" -> {
                val category = (call.argument<String>("category") ?: "photos").lowercase()
                val limit = (call.argument<Int>("limit") ?: 250).coerceIn(1, 500)
                val ctx = context
                if (ctx == null) {
                    result.success(emptyList<Map<String, Any>>())
                    return
                }
                Thread {
                    val items = mutableListOf<Map<String, Any>>()
                    try {
                        val contentUri = when (category) {
                            "photos" -> android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                            "videos" -> android.provider.MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                            "audio" -> android.provider.MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                            "downloads" -> if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
                                android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI
                            } else {
                                android.provider.MediaStore.Files.getContentUri("external")
                            }
                            else -> android.provider.MediaStore.Files.getContentUri("external")
                        }
                        val projection = arrayOf(
                            android.provider.MediaStore.MediaColumns._ID,
                            android.provider.MediaStore.MediaColumns.DISPLAY_NAME,
                            android.provider.MediaStore.MediaColumns.SIZE,
                            android.provider.MediaStore.MediaColumns.DATE_MODIFIED,
                            android.provider.MediaStore.MediaColumns.DATA
                        )
                        val selection: String? = when (category) {
                            "documents" -> "${android.provider.MediaStore.MediaColumns.MIME_TYPE} IN ('application/pdf','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/vnd.ms-powerpoint','application/vnd.openxmlformats-officedocument.presentationml.presentation')"
                            "archives" -> "${android.provider.MediaStore.MediaColumns.MIME_TYPE} IN ('application/zip','application/x-rar-compressed','application/x-7z-compressed','application/gzip','application/x-tar')"
                            "apps" -> "${android.provider.MediaStore.MediaColumns.DISPLAY_NAME} LIKE '%.apk'"
                            else -> null
                        }
                        ctx.contentResolver.query(
                            contentUri,
                            projection,
                            selection,
                            null,
                            "${android.provider.MediaStore.MediaColumns.DATE_MODIFIED} DESC"
                        )?.use { cursor ->
                            val idCol = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns._ID)
                            val nameCol = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.DISPLAY_NAME)
                            val sizeCol = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.SIZE)
                            val modCol = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.DATE_MODIFIED)
                            val dataCol = cursor.getColumnIndex(android.provider.MediaStore.MediaColumns.DATA)

                            while (cursor.moveToNext() && items.size < limit) {
                                val dataPath = if (dataCol >= 0) cursor.getString(dataCol) else null
                                val id = if (idCol >= 0) cursor.getLong(idCol) else -1L
                                val name = (if (nameCol >= 0) cursor.getString(nameCol) else null)
                                    ?: dataPath?.substringAfterLast('/')
                                    ?: "item_$id"
                                val size = if (sizeCol >= 0) cursor.getLong(sizeCol) else 0L
                                val modSec = if (modCol >= 0) cursor.getLong(modCol) else 0L
                                if (size <= 0L && dataPath.isNullOrBlank()) continue
                                val resolvedPath = if (!dataPath.isNullOrBlank() && java.io.File(dataPath).exists()) {
                                    dataPath
                                } else if (id >= 0) {
                                    android.content.ContentUris.withAppendedId(contentUri, id).toString()
                                } else {
                                    continue
                                }
                                items.add(mapOf(
                                    "path" to resolvedPath,
                                    "name" to name,
                                    "sizeBytes" to size,
                                    "modifiedMs" to (modSec * 1000L)
                                ))
                            }
                        }
                    } catch (_: Exception) {}
                    mainHandler.post {
                        result.success(items)
                    }
                }.start()
            }
            "shareFiles" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                val title = call.argument<String>("title") ?: "Share via..."
                val ctx = context
                if (ctx == null || paths.isEmpty()) {
                    result.error("INVALID_SHARE", "Context or paths invalid", null)
                    return
                }
                try {
                    val shareIntent = buildMultiShareIntent(ctx, paths)
                    if (shareIntent == null) {
                        result.error("NO_FILES", "No readable files found to share", null)
                        return
                    }
                    val chooser = android.content.Intent.createChooser(shareIntent, title).apply {
                        addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    ctx.startActivity(chooser)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SHARE_FAILED", e.message, null)
                }
            }
            "shareViaQuickShare" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                val ctx = context
                if (ctx == null || paths.isEmpty()) {
                    result.error("INVALID_SHARE", "Context or paths invalid", null)
                    return
                }
                try {
                    val shareIntent = buildMultiShareIntent(ctx, paths)
                    if (shareIntent == null) {
                        result.error("NO_FILES", "No readable files found to share", null)
                        return
                    }
                    // Attempt direct launch of Google Play Services Quick Share / Nearby Share target
                    val candidates = ctx.packageManager.queryIntentActivities(shareIntent, 0)
                    val quickShareTarget = candidates.firstOrNull { info ->
                        val pkg = info.activityInfo.packageName.lowercase()
                        val cls = info.activityInfo.name.lowercase()
                        (pkg == "com.google.android.gms" && (cls.contains("nearby") || cls.contains("share"))) ||
                            pkg.contains("quickshare") ||
                            cls.contains("quickshare")
                    }
                    if (quickShareTarget != null) {
                        shareIntent.setClassName(
                            quickShareTarget.activityInfo.packageName,
                            quickShareTarget.activityInfo.name
                        )
                        ctx.startActivity(shareIntent)
                        result.success("quick_share_direct")
                    } else {
                        // Clean fallback to Android System Share Sheet (where Quick Share is pinned at top)
                        val chooser = android.content.Intent.createChooser(shareIntent, "Share via Quick Share or Apps").apply {
                            addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                            addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        ctx.startActivity(chooser)
                        result.success("system_chooser")
                    }
                } catch (e: Exception) {
                    result.error("QUICK_SHARE_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun buildMultiShareIntent(ctx: android.content.Context, paths: List<String>): android.content.Intent? {
        val uris = ArrayList<android.net.Uri>()
        val mimeTypes = HashSet<String>()
        for (raw in paths) {
            if (raw.startsWith("content://")) {
                val uri = android.net.Uri.parse(raw)
                uris.add(uri)
                val mime = ctx.contentResolver.getType(uri) ?: "*/*"
                mimeTypes.add(mime)
            } else {
                val file = java.io.File(raw)
                if (file.exists() && file.isFile) {
                    val uri = androidx.core.content.FileProvider.getUriForFile(
                        ctx,
                        "${ctx.packageName}.fileprovider",
                        file
                    )
                    uris.add(uri)
                    val ext = file.extension.lowercase()
                    val mime = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
                    mimeTypes.add(mime)
                }
            }
        }
        if (uris.isEmpty()) return null

        val commonMime = when {
            mimeTypes.size == 1 -> mimeTypes.first()
            mimeTypes.all { it.startsWith("image/") } -> "image/*"
            mimeTypes.all { it.startsWith("video/") } -> "video/*"
            mimeTypes.all { it.startsWith("audio/") } -> "audio/*"
            else -> "*/*"
        }

        val intent = if (uris.size == 1) {
            android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                type = commonMime
                putExtra(android.content.Intent.EXTRA_STREAM, uris.first())
                clipData = android.content.ClipData.newRawUri("PeerLink Share", uris.first())
            }
        } else {
            android.content.Intent(android.content.Intent.ACTION_SEND_MULTIPLE).apply {
                type = commonMime
                putParcelableArrayListExtra(android.content.Intent.EXTRA_STREAM, uris)
                val clip = android.content.ClipData.newRawUri("PeerLink Share", uris.first())
                for (i in 1 until uris.size) {
                    clip.addItem(android.content.ClipData.Item(uris[i]))
                }
                clipData = clip
            }
        }
        intent.addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        return intent
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        this.eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        this.eventSink = null
    }

    private fun sendEvent(event: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(event)
        }
    }
}
