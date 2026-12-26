package org.peerlink.core.mesh.bitchat;

import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.List;
import org.junit.Test;
import static org.junit.Assert.*;

public class BitchatFragmentManagerTest {

    @Test
    public void fragmentsAndReassemblesOutOfOrderPacket() {
        BitchatFragmentManager sender = new BitchatFragmentManager();
        BitchatFragmentManager receiver = new BitchatFragmentManager();

        byte[] peer = new byte[] { 1, 2, 3, 4, 5, 6, 7, 8 };
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < 1600; i++) sb.append((char) ('a' + (i % 26)));
        byte[] payload = sb.toString().getBytes(StandardCharsets.UTF_8);

        BitchatBinaryProtocol.Packet original = new BitchatBinaryProtocol.Packet(
            1, BitchatConstants.TYPE_MESSAGE, peer, null,
            1_700_000_000_000L, payload, null, 7, null, null, false
        );

        List<BitchatBinaryProtocol.Packet> frags = sender.createFragments(original);
        // Use non-compressible data if needed
        if (frags.size() == 1) {
            byte[] randomish = new byte[1800];
            for (int i = 0; i < randomish.length; i++) {
                randomish[i] = (byte) ((i * 37 + 13) ^ (i >>> 3));
            }
            original = new BitchatBinaryProtocol.Packet(
                1, BitchatConstants.TYPE_MESSAGE, peer, null,
                1_700_000_000_000L, randomish, null, 7, null, null, false
            );
            frags = sender.createFragments(original);
        }
        assertTrue("Expected >1 fragments", frags.size() > 1);

        List<BitchatBinaryProtocol.Packet> reversed = new java.util.ArrayList<>(frags);
        Collections.reverse(reversed);

        BitchatBinaryProtocol.Packet reassembled = null;
        for (BitchatBinaryProtocol.Packet f : reversed) {
            reassembled = receiver.handleFragment(f);
        }
        assertNotNull(reassembled);
        assertArrayEquals(original.payload, reassembled.payload);
        assertEquals(0, receiver.activeSetCount());
    }
}
