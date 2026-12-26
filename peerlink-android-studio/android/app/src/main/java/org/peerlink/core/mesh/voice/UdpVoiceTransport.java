package org.peerlink.core.mesh.voice;

import java.io.Closeable;
import java.io.IOException;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.net.SocketException;
import java.net.SocketTimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;

/**
 * Low-latency LAN / Wi-Fi Direct UDP transport for PLV1 voice packets.
 *
 * Eliminates TCP / RFCOMM head-of-line blocking: a dropped datagram is skipped
 * instead of stalling subsequent voice frames. Uses the exact same 16-byte PLV1
 * wire format as Bluetooth and BLE Mesh.
 */
public final class UdpVoiceTransport implements Closeable {
    public static final int DEFAULT_PORT = 45831;
    private static final int MAX_DATAGRAM_BYTES = VoiceFramePacket.HEADER_SIZE + VoiceFramePacket.MAX_PAYLOAD_SIZE;

    private final DatagramSocket socket;
    private final AtomicBoolean running = new AtomicBoolean(false);
    private volatile InetAddress remoteAddress;
    private volatile int remotePort = DEFAULT_PORT;
    private Thread rxThread;

    public UdpVoiceTransport(int bindPort) throws SocketException {
        this.socket = new DatagramSocket(bindPort);
        this.socket.setSoTimeout(200);
        try {
            // Mark traffic as expedited voice (DSCP EF-like TOS hint where supported)
            this.socket.setTrafficClass(0xB8);
        } catch (SocketException ignored) {
        }
    }

    public int getLocalPort() {
        return socket.getLocalPort();
    }

    public void setRemoteTarget(String host, int port) throws IOException {
        if (host == null || host.trim().isEmpty()) {
            throw new IllegalArgumentException("host must not be empty");
        }
        this.remoteAddress = InetAddress.getByName(host.trim());
        this.remotePort = port > 0 && port <= 65535 ? port : DEFAULT_PORT;
    }

    public boolean hasRemoteTarget() {
        return remoteAddress != null;
    }

    public void startReceiving(Consumer<VoiceFramePacket> onPacket) {
        if (running.getAndSet(true)) return;
        rxThread = new Thread(() -> {
            byte[] buf = new byte[MAX_DATAGRAM_BYTES];
            DatagramPacket dgram = new DatagramPacket(buf, buf.length);
            while (running.get() && !socket.isClosed()) {
                try {
                    socket.receive(dgram);
                    byte[] raw = new byte[dgram.getLength()];
                    System.arraycopy(dgram.getData(), dgram.getOffset(), raw, 0, dgram.getLength());
                    VoiceFramePacket pkt = VoiceFramePacket.decode(raw);
                    if (onPacket != null) {
                        onPacket.accept(pkt);
                    }
                } catch (SocketTimeoutException ignored) {
                    // Normal poll timeout so loop checks running flag promptly
                } catch (IllegalArgumentException ignored) {
                    // Drop malformed/oversized datagrams safely
                } catch (IOException e) {
                    if (!running.get()) break;
                }
            }
        }, "peerlink-udp-voice-rx");
        rxThread.setDaemon(true);
        rxThread.start();
    }

    public boolean send(VoiceFramePacket packet) {
        InetAddress addr = remoteAddress;
        if (packet == null || addr == null || socket.isClosed()) {
            return false;
        }
        try {
            byte[] wire = packet.encode();
            DatagramPacket dgram = new DatagramPacket(wire, wire.length, addr, remotePort);
            socket.send(dgram);
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    @Override
    public void close() {
        running.set(false);
        socket.close();
        if (rxThread != null) {
            rxThread.interrupt();
            rxThread = null;
        }
    }
}
