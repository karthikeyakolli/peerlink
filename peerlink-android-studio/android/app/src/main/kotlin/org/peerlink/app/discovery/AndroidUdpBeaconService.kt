package org.peerlink.app.discovery

import android.util.Log
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.SocketException
import java.nio.charset.StandardCharsets
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Unified UDP broadcast discovery beacon service on port 45824 (`PEERLINK_PEER`).
 *
 * Broadcasts presence every 3 seconds to `255.255.255.255` and each active non-loopback
 * IPv4 interface's directed broadcast address, and listens on port 45824 for peer beacons.
 */
class AndroidUdpBeaconService(
    private val onPeerBeacon: (
        id: String,
        name: String,
        host: String,
        port: Int,
        platform: String
    ) -> Unit
) {
    companion object {
        private const val TAG = "AndroidUdpBeacon"
        const val BEACON_PORT = 45824
        const val DEFAULT_TCP_PORT = 8765
        const val DEFAULT_HEARTBEAT_PORT = 8766
        const val BEACON_TYPE = "PEERLINK_PEER"
        private const val BEACON_INTERVAL_MS = 3_000L
        private const val RECEIVE_BUFFER_SIZE = 2048
        private const val MAX_ERROR_LOGS = 5
    }

    private val running = AtomicBoolean(false)
    private val sendErrorCount = AtomicInteger(0)
    private val receiveErrorCount = AtomicInteger(0)

    @Volatile private var localPeerId: String = ""
    @Volatile private var displayName: String = "Android Device"
    @Volatile private var tcpPort: Int = DEFAULT_TCP_PORT
    @Volatile private var heartbeatPort: Int = DEFAULT_HEARTBEAT_PORT

    @Volatile private var socket: DatagramSocket? = null
    @Volatile private var senderThread: Thread? = null
    @Volatile private var receiverThread: Thread? = null

    fun isRunning(): Boolean = running.get()

    @Synchronized
    fun start(
        localPeerId: String,
        displayName: String,
        tcpPort: Int = DEFAULT_TCP_PORT,
        heartbeatPort: Int = DEFAULT_HEARTBEAT_PORT
    ) {
        this.localPeerId = localPeerId.trim()
        this.displayName = displayName.trim().ifEmpty { "Android Device" }
        this.tcpPort = if (tcpPort > 0) tcpPort else DEFAULT_TCP_PORT
        this.heartbeatPort = if (heartbeatPort > 0) heartbeatPort else DEFAULT_HEARTBEAT_PORT

        if (running.get()) {
            // Already running; trigger an immediate beacon with updated metadata on a daemon thread.
            Thread({ sendBeaconOnce() }, "peerlink-udp-beacon-burst").apply {
                isDaemon = true
                start()
            }
            return
        }

        val boundSocket = try {
            DatagramSocket(null).apply {
                reuseAddress = true
                broadcast = true
                soTimeout = 1_500
                bind(InetSocketAddress(BEACON_PORT))
            }
        } catch (e: Exception) {
            logBounded(receiveErrorCount, "Failed to bind UDP beacon port $BEACON_PORT: ${e.message}")
            return
        }

        socket = boundSocket
        sendErrorCount.set(0)
        receiveErrorCount.set(0)
        running.set(true)

        receiverThread = Thread({ receiveLoop(boundSocket) }, "peerlink-udp-beacon-rx").apply {
            isDaemon = true
            start()
        }

        senderThread = Thread({ sendLoop() }, "peerlink-udp-beacon-tx").apply {
            isDaemon = true
            start()
        }

        Log.i(TAG, "Started UDP $BEACON_PORT beacon service for peer=${this.localPeerId}")
    }

    @Synchronized
    fun stop() {
        val wasRunning = running.getAndSet(false)
        val currentSocket = socket
        socket = null
        try {
            currentSocket?.close()
        } catch (_: Exception) {}

        try {
            senderThread?.interrupt()
        } catch (_: Exception) {}
        try {
            receiverThread?.interrupt()
        } catch (_: Exception) {}

        senderThread = null
        receiverThread = null

        if (wasRunning) {
            Log.i(TAG, "Stopped UDP $BEACON_PORT beacon service")
        }
    }

    private fun sendLoop() {
        while (running.get() && !Thread.currentThread().isInterrupted) {
            sendBeaconOnce()
            try {
                Thread.sleep(BEACON_INTERVAL_MS)
            } catch (_: InterruptedException) {
                break
            }
        }
    }

    private fun sendBeaconOnce() {
        val activeSocket = socket ?: return
        if (activeSocket.isClosed || !running.get()) return

        val peerId = localPeerId
        if (peerId.isEmpty()) return

        val ifaceInfo = collectActiveIpv4Interfaces()
        val hostIp = ifaceInfo.localIps.firstOrNull() ?: ""

        val payloadBytes = try {
            val json = JSONObject().apply {
                put("type", BEACON_TYPE)
                put("id", peerId)
                put("name", displayName)
                put("platform", "android")
                put("host", hostIp)
                put("port", tcpPort)
                put("hbPort", heartbeatPort)
                put("ts", System.currentTimeMillis())
            }
            json.toString().toByteArray(StandardCharsets.UTF_8)
        } catch (e: Exception) {
            logBounded(sendErrorCount, "Failed to encode beacon payload: ${e.message}")
            return
        }

        val targets = LinkedHashSet<InetAddress>()
        try {
            targets.add(InetAddress.getByName("255.255.255.255"))
        } catch (_: Exception) {}
        targets.addAll(ifaceInfo.broadcastAddresses)

        for (target in targets) {
            if (!running.get() || activeSocket.isClosed) break
            try {
                val packet = DatagramPacket(payloadBytes, payloadBytes.size, target, BEACON_PORT)
                activeSocket.send(packet)
            } catch (e: Exception) {
                logBounded(sendErrorCount, "UDP beacon send failed to ${target.hostAddress}: ${e.message}")
            }
        }
    }

    private fun receiveLoop(activeSocket: DatagramSocket) {
        val buffer = ByteArray(RECEIVE_BUFFER_SIZE)
        while (running.get() && !activeSocket.isClosed && !Thread.currentThread().isInterrupted) {
            try {
                val packet = DatagramPacket(buffer, buffer.size)
                activeSocket.receive(packet)
                handlePacket(packet)
            } catch (_: java.net.SocketTimeoutException) {
                // Expected timeout to periodically re-check `running`.
            } catch (e: SocketException) {
                if (!running.get() || activeSocket.isClosed) {
                    break
                }
                logBounded(receiveErrorCount, "UDP beacon receive socket error: ${e.message}")
            } catch (e: Exception) {
                if (!running.get() || activeSocket.isClosed) {
                    break
                }
                logBounded(receiveErrorCount, "UDP beacon receive error: ${e.message}")
            }
        }
    }

    private fun handlePacket(packet: DatagramPacket) {
        val length = packet.length
        if (length <= 0) return

        val raw = String(packet.data, packet.offset, length, StandardCharsets.UTF_8)
        val json = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }

        if (json.optString("type") != BEACON_TYPE) return

        val peerId = json.optString("id", "").trim()
        if (peerId.isEmpty() || peerId == localPeerId) return

        val senderIpRaw = packet.address?.hostAddress?.trim().orEmpty().substringBefore('%')
        val senderIp = if (senderIpRaw.startsWith("::ffff:", ignoreCase = true)) {
            senderIpRaw.substring(7)
        } else {
            senderIpRaw
        }
        val payloadHostRaw = json.optString("host", "").trim().substringBefore('%')
        val payloadHost = if (payloadHostRaw.startsWith("::ffff:", ignoreCase = true)) {
            payloadHostRaw.substring(7)
        } else {
            payloadHostRaw
        }
        val host = senderIp.ifEmpty { payloadHost }
        if (host.isEmpty() || host == "127.0.0.1" || host == "0.0.0.0" || host == "::1") return

        val localIps = collectActiveIpv4Interfaces().localIps
        if (localIps.contains(host)) return

        val name = if (json.isNull("name")) {
            host
        } else {
            json.optString("name", host).trim().ifEmpty { host }
        }
        val port = json.optInt("port", DEFAULT_TCP_PORT).let { if (it in 1..65535) it else DEFAULT_TCP_PORT }
        val platform = json.optString("platform", "unknown").trim().lowercase()

        try {
            onPeerBeacon(peerId, name, host, port, platform)
        } catch (e: Exception) {
            logBounded(receiveErrorCount, "onPeerBeacon callback failed: ${e.message}")
        }
    }

    private data class Ipv4InterfaceInfo(
        val localIps: Set<String>,
        val broadcastAddresses: Set<InetAddress>
    )

    private fun collectActiveIpv4Interfaces(): Ipv4InterfaceInfo {
        val localIps = LinkedHashSet<String>()
        val broadcasts = LinkedHashSet<InetAddress>()
        try {
            val interfaces = NetworkInterface.getNetworkInterfaces() ?: return Ipv4InterfaceInfo(localIps, broadcasts)
            while (interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                try {
                    if (!iface.isUp || iface.isLoopback) continue
                    for (ifaceAddr in iface.interfaceAddresses) {
                        val addr = ifaceAddr.address
                        if (addr !is Inet4Address || addr.isLoopbackAddress) continue
                        val hostAddr = addr.hostAddress ?: continue
                        localIps.add(hostAddr)
                        val bcast = ifaceAddr.broadcast
                        if (bcast != null) {
                            broadcasts.add(bcast)
                        } else {
                            // Fallback /24 directed broadcast when OS reports null broadcast address.
                            val parts = hostAddr.split('.')
                            if (parts.size == 4) {
                                try {
                                    broadcasts.add(InetAddress.getByName("${parts[0]}.${parts[1]}.${parts[2]}.255"))
                                } catch (_: Exception) {}
                            }
                        }
                    }
                } catch (_: Exception) {}
            }
        } catch (_: Exception) {}
        return Ipv4InterfaceInfo(localIps, broadcasts)
    }

    private fun logBounded(counter: AtomicInteger, message: String) {
        val count = counter.incrementAndGet()
        if (count <= MAX_ERROR_LOGS) {
            Log.w(TAG, message)
        } else if (count == MAX_ERROR_LOGS + 1) {
            Log.w(TAG, "Suppressing further UDP beacon errors (>$MAX_ERROR_LOGS)")
        }
    }
}
