package org.peerlink.core.android.discovery;

import org.peerlink.core.transport.TransportConnection;
import org.peerlink.core.transport.TransportProvider;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.net.ConnectException;
import java.net.InetSocketAddress;
import java.net.SocketTimeoutException;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Objects;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

/**
 * Universal transport abstraction and route selection engine.
 * Selects, evaluates, and falls back across available network routes for a target peer
 * without exposing radio-specific logic to the transfer layer.
 */
public class TransportRouteSelector {
    private static final Logger log = LoggerFactory.getLogger(TransportRouteSelector.class);

    private final TransportProvider transportProvider;
    private final long perRouteTimeoutMs;

    public TransportRouteSelector(TransportProvider transportProvider) {
        this(transportProvider, 3000L);
    }

    public TransportRouteSelector(TransportProvider transportProvider, long perRouteTimeoutMs) {
        this.transportProvider = Objects.requireNonNull(transportProvider, "transportProvider is required");
        this.perRouteTimeoutMs = perRouteTimeoutMs;
    }

    /**
     * Attempts to connect to the target peer using the best available route,
     * falling back to lower-priority routes if earlier attempts fail.
     */
    public CompletableFuture<TransportConnectionResult> connectWithFallbackAsync(DiscoveredPeerRecord peer) {
        Objects.requireNonNull(peer, "peer must not be null");
        List<PeerTransportRoute> candidateRoutes = new ArrayList<>(peer.getAvailableRoutes());

        if (candidateRoutes.isEmpty()) {
            return CompletableFuture.failedFuture(
                    new IOException("No available routes found for peer: " + peer.getPeerId().getValue())
            );
        }

        CompletableFuture<TransportConnectionResult> resultFuture = new CompletableFuture<>();
        tryRouteAtIndex(peer, candidateRoutes, 0, new ArrayList<>(), null, resultFuture);
        return resultFuture;
    }

    private void tryRouteAtIndex(DiscoveredPeerRecord peer,
                                 List<PeerTransportRoute> routes,
                                 int index,
                                 List<String> failureReasons,
                                 String lastUserReason,
                                 CompletableFuture<TransportConnectionResult> resultFuture) {
        if (index >= routes.size()) {
            String combinedReasons = String.join("; ", failureReasons);
            String userReason = (lastUserReason != null && !lastUserReason.isBlank())
                    ? lastUserReason
                    : "Transfer failed. Retry.";
            log.warn("All {} route(s) failed for peer {} [{}]: {}",
                    routes.size(), peer.getDisplayName(), peer.getPeerId().getValue(), combinedReasons);
            resultFuture.completeExceptionally(new IOException(userReason));
            return;
        }

        PeerTransportRoute route = routes.get(index);
        log.info("Attempting route [{}/{}] for {}: {} ({}:{})",
                index + 1, routes.size(), peer.getDisplayName(),
                route.getDiscoveryTechnology(), route.getHostAddress(), route.getPort());

        InetSocketAddress socketAddress = new InetSocketAddress(route.getHostAddress(), route.getPort());

        CompletableFuture<TransportConnection> connectFuture = transportProvider.connectAsync(socketAddress, route.getSocketBinder());

        // Bounded per-route timeout
        CompletableFuture<TransportConnection> timedFuture = connectFuture.orTimeout(perRouteTimeoutMs, TimeUnit.MILLISECONDS);

        timedFuture.thenAccept(connection -> {
            log.info("Successfully connected to {} via route: {}", peer.getDisplayName(), route);
            route.markSuccess();
            resultFuture.complete(new TransportConnectionResult(connection, route, index > 0));
        }).exceptionally(ex -> {
            Throwable cause = unwrapCause(ex);
            String detail = cause.getMessage();
            if (detail == null || detail.trim().isEmpty()) {
                detail = cause.getClass().getSimpleName();
            }
            String reason = route.getDiscoveryTechnology() + "@" + route.getHostAddress() + ":" + route.getPort() +
                    " failed: " + detail;
            String userReason = toSimpleUserReason(cause);
            log.warn("Route attempt failed: {} (userReason='{}'). Falling back to next candidate...", reason, userReason);
            route.markFailure();
            failureReasons.add(reason);

            // Sequential fallback to next candidate route
            tryRouteAtIndex(peer, routes, index + 1, failureReasons, userReason, resultFuture);
            return null;
        });
    }

    private static Throwable unwrapCause(Throwable ex) {
        Throwable current = ex;
        while ((current instanceof CompletionException || current instanceof ExecutionException)
                && current.getCause() != null) {
            current = current.getCause();
        }
        return current != null ? current : new IOException("Unknown error");
    }

    /**
     * Maps a transport failure cause to a concise user-facing reason (4 words or fewer).
     */
    public static String toSimpleUserReason(Throwable ex) {
        if (ex == null) {
            return "Transfer failed. Retry.";
        }
        Throwable cause = unwrapCause(ex);
        String msg = cause.getMessage() != null ? cause.getMessage().toLowerCase(Locale.ROOT) : "";
        if (cause instanceof ConnectException || msg.contains("refused") || msg.contains("econnrefused")) {
            return "Other phone not open";
        }
        if (cause instanceof SocketTimeoutException || cause instanceof TimeoutException
                || msg.contains("timeout") || msg.contains("timed out")) {
            return "Connection timed out";
        }
        if (cause instanceof UnknownHostException || msg.contains("unreachable")
                || msg.contains("enetunreach") || msg.contains("ehostunreach")) {
            return "Not on same Wi-Fi";
        }
        return "Transfer failed. Retry.";
    }

    /**
     * Encapsulates the successful connection and metadata about the chosen route.
     */
    public record TransportConnectionResult(
            TransportConnection connection,
            PeerTransportRoute chosenRoute,
            boolean didFallback
    ) {}
}
