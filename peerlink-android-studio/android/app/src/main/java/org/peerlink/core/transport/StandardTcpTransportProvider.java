package org.peerlink.core.transport;

import org.peerlink.protocol.v1.TransportType;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.StandardSocketOptions;
import java.nio.channels.ServerSocketChannel;
import java.nio.channels.SocketChannel;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Real Java NIO TCP Transport Provider.
 * Requires no external native libraries or shaded frameworks; operates over standard OS TCP sockets.
 */
public class StandardTcpTransportProvider implements TransportProvider {

    private static final Logger log = LoggerFactory.getLogger(StandardTcpTransportProvider.class);
    private static final int SOCKET_BUFFER_BYTES = 4 * 1024 * 1024;
    private static final int CONNECT_TIMEOUT_MS = 8000;

    private final String bindHost;
    private volatile ServerSocketChannel serverChannel;
    private int listeningPort = 0;
    private final AtomicBoolean isListening = new AtomicBoolean(false);
    private Thread acceptThread;

    public StandardTcpTransportProvider() {
        this("127.0.0.1");
    }

    public StandardTcpTransportProvider(String bindHost) {
        this.bindHost = (bindHost != null && !bindHost.isBlank()) ? bindHost : "127.0.0.1";
    }

    @Override
    public TransportType getTransportType() {
        return TransportType.TRANSPORT_TYPE_DIRECT_TCP_TLS;
    }

    @Override
    public boolean isAvailable() {
        return true;
    }

    @Override
    public int getPriority() {
        return 2; // Priority 2 (Direct TCP/TLS fallback if QUIC is unavailable)
    }

    @Override
    public synchronized void startListening(int port, TransportConnectionListener listener) throws IOException {
        if (!isListening.compareAndSet(false, true)) {
            throw new IllegalStateException("TCP transport already listening on port " + listeningPort);
        }

        try {
            serverChannel = ServerSocketChannel.open();
            serverChannel.setOption(StandardSocketOptions.SO_REUSEADDR, true);
            serverChannel.bind(new InetSocketAddress(bindHost, port));
            this.listeningPort = ((InetSocketAddress) serverChannel.getLocalAddress()).getPort();

            log.info("Standard TCP transport listening on {}:{}", bindHost, listeningPort);

            acceptThread = new Thread(() -> runAcceptLoop(listener), "peerlink-tcp-acceptor-" + listeningPort);
            acceptThread.setDaemon(true);
            acceptThread.start();
        } catch (IOException e) {
            isListening.set(false);
            if (serverChannel != null && serverChannel.isOpen()) {
                serverChannel.close();
            }
            throw e;
        }
    }

    private void runAcceptLoop(TransportConnectionListener listener) {
        while (isListening.get()) {
            ServerSocketChannel ch = serverChannel;
            if (ch == null || !ch.isOpen()) {
                break;
            }
            SocketChannel clientChannel = null;
            StandardTcpTransportConnection connection = null;
            try {
                clientChannel = ch.accept();
                if (clientChannel != null) {
                    configureSocket(clientChannel);
                    connection = new StandardTcpTransportConnection(
                            clientChannel, TransportType.TRANSPORT_TYPE_DIRECT_TCP_TLS);
                    connection.startReading();
                    listener.onConnectionAccepted(connection);
                }
            } catch (Exception e) {
                if (connection != null) {
                    try {
                        connection.close();
                    } catch (IOException closeEx) {
                        log.debug("Error closing failed accepted connection: {}", closeEx.getMessage());
                    }
                } else if (clientChannel != null) {
                    try {
                        clientChannel.close();
                    } catch (IOException closeEx) {
                        log.debug("Error closing failed accepted socket channel: {}", closeEx.getMessage());
                    }
                }
                if (!isListening.get() || !ch.isOpen()) {
                    if (isListening.get()) {
                        log.debug("Accept loop terminated or interrupted: {}", e.getMessage());
                    }
                    break;
                }
                log.error("Error handling accepted TCP connection: {}", e.getMessage(), e);
            }
        }
    }

    private void configureSocket(SocketChannel channel) throws IOException {
        channel.setOption(StandardSocketOptions.TCP_NODELAY, true);
        channel.setOption(StandardSocketOptions.SO_KEEPALIVE, true);
        try {
            channel.socket().setReceiveBufferSize(SOCKET_BUFFER_BYTES);
        } catch (Exception e) {
            log.debug("OS clamped or rejected SO_RCVBUF={}: {}", SOCKET_BUFFER_BYTES, e.getMessage());
        }
        try {
            channel.socket().setSendBufferSize(SOCKET_BUFFER_BYTES);
        } catch (Exception e) {
            log.debug("OS clamped or rejected SO_SNDBUF={}: {}", SOCKET_BUFFER_BYTES, e.getMessage());
        }
    }

    @Override
    public int getListeningPort() {
        return listeningPort;
    }

    @Override
    public CompletableFuture<TransportConnection> connectAsync(InetSocketAddress remoteAddress) {
        return connectAsync(remoteAddress, null);
    }

    @Override
    public CompletableFuture<TransportConnection> connectAsync(InetSocketAddress remoteAddress, PreConnectSocketBinder socketBinder) {
        return CompletableFuture.supplyAsync(() -> {
            SocketChannel channel = null;
            try {
                channel = SocketChannel.open();
                configureSocket(channel);
                if (socketBinder != null) {
                    socketBinder.bind(channel.socket());
                }
                channel.socket().connect(remoteAddress, CONNECT_TIMEOUT_MS);
                StandardTcpTransportConnection connection = new StandardTcpTransportConnection(
                        channel, TransportType.TRANSPORT_TYPE_DIRECT_TCP_TLS);
                connection.startReading();
                return connection;
            } catch (Throwable t) {
                if (channel != null) {
                    try {
                        channel.close();
                    } catch (IOException closeEx) {
                        t.addSuppressed(closeEx);
                    }
                }
                if (t instanceof IOException) {
                    throw new RuntimeException("Failed to connect to " + remoteAddress + ": " + t.getMessage(), t);
                }
                throw t instanceof RuntimeException ? (RuntimeException) t : new RuntimeException(t);
            }
        });
    }

    @Override
    public synchronized void stopListening() {
        if (isListening.compareAndSet(true, false)) {
            log.info("Stopping Standard TCP transport on port {}", listeningPort);
            try {
                if (serverChannel != null && serverChannel.isOpen()) {
                    serverChannel.close();
                }
            } catch (IOException e) {
                log.warn("Error closing server channel: {}", e.getMessage());
            }
            if (acceptThread != null) {
                acceptThread.interrupt();
            }
        }
    }

    @Override
    public void close() throws IOException {
        stopListening();
    }
}
