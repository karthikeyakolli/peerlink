package org.peerlink.core.mesh.router;

import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.Test;
import org.peerlink.core.mesh.nativeproto.PeerLinkMeshPacket;
import static org.junit.Assert.*;

public class MeshRouterTest {

    @Test
    public void multiHopRelayDeduplicatesAndRespectsTtl() {
        MeshRouter relayB = new MeshRouter("peer_b");

        assertEquals(
            MeshRouter.RelayDecision.RELAY_ONLY,
            relayB.evaluateInbound("msg_1", "peer_a", "peer_c", false, 5)
        );
        // Duplicate dropped
        assertEquals(
            MeshRouter.RelayDecision.DROP_DUPLICATE,
            relayB.evaluateInbound("msg_1", "peer_a", "peer_c", false, 5)
        );
        // TTL=1 exhausted for non-local destination
        assertEquals(
            MeshRouter.RelayDecision.DROP_TTL_EXHAUSTED,
            relayB.evaluateInbound("msg_2", "peer_a", "peer_c", false, 1)
        );
        // Broadcast delivered locally and relayed
        assertEquals(
            MeshRouter.RelayDecision.DELIVER_LOCAL_AND_RELAY,
            relayB.evaluateInbound("msg_3", "peer_a", "", true, 4)
        );
    }

    @Test
    public void outboxQueuesRetriesAcksAndExpires() {
        AtomicLong clock = new AtomicLong(1_000L);
        MeshRouter router = new MeshRouter("peer_a", clock::get);

        assertTrue(router.enqueueOutbox(
            "m1", "peer_c", MeshRouter.ProtocolFamily.PEERLINK_NATIVE,
            "hello".getBytes(StandardCharsets.UTF_8), 60_000L
        ));
        assertEquals(1, router.getOutboxCount());

        // Not connected: drain returns empty
        assertEquals(0, router.drainDueRetries(true).size());

        router.markPeerConnected("peer_c");
        assertEquals(1, router.drainDueRetries(true).size());
        // Immediate retry blocked by backoff
        assertEquals(0, router.drainDueRetries(true).size());

        router.acknowledgeOutbox("m1");
        assertEquals(0, router.getOutboxCount());
    }

    @Test
    public void nativePacketRoundTripAndRejectsForeignMagic() {
        PeerLinkMeshPacket pkt = new PeerLinkMeshPacket(
            PeerLinkMeshPacket.PROTOCOL_VERSION,
            PeerLinkMeshPacket.MessageType.PRIVATE_MESSAGE,
            "id-1", "conv-1", "alice", "bob", "",
            1000L, 9000L, 7, 6,
            "secret".getBytes(StandardCharsets.UTF_8)
        );
        byte[] raw = pkt.encode();
        assertNotNull(raw);
        PeerLinkMeshPacket decoded = PeerLinkMeshPacket.decode(raw);
        assertNotNull(decoded);
        assertEquals("alice", decoded.senderPeerId);
        assertEquals("bob", decoded.destinationPeerId);
        assertEquals(6, decoded.ttl);
        assertEquals("secret", new String(decoded.payload, StandardCharsets.UTF_8));

        // Bitchat packet bytes must never decode as native PLM1
        assertNull(PeerLinkMeshPacket.decode(new byte[] { 1, 2, 0, 7, 0, 0, 0, 0 }));
    }
}
