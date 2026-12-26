package org.peerlink.core.mesh.voice;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Pluggable voice codec registry supporting Phase 3 codec negotiation.
 *
 * Built-in default: IMA-ADPCM 8 kHz 4-bit (~32 kbps, zero native deps).
 * Optional native codecs (e.g. Opus 16 kHz 12-16 kbps, Codec2 3200 bps) can be
 * registered at runtime without coupling the pure-Java core to native libraries.
 */
public final class VoiceCodecAdapter {
    public interface Codec {
        byte getCodecId();
        String getName();
        int getTargetBitrateBps();
        byte[] encodePcm16k(byte[] pcm16k, int length);
        byte[] decodeToPcm16k(byte[] encoded);
        void reset();
    }

    private static final class BuiltinImaAdpcmCodec implements Codec {
        private final ImaAdpcmCodec impl = new ImaAdpcmCodec();

        @Override public byte getCodecId() { return VoiceFramePacket.CODEC_IMA_ADPCM_8K; }
        @Override public String getName() { return "IMA-ADPCM 8kHz"; }
        @Override public int getTargetBitrateBps() { return 32_000; }
        @Override public byte[] encodePcm16k(byte[] pcm16k, int length) {
            return impl.encodePcm16kToAdpcm8k(pcm16k, length);
        }
        @Override public byte[] decodeToPcm16k(byte[] encoded) {
            return ImaAdpcmCodec.decodeAdpcm8kToPcm16k(encoded);
        }
        @Override public void reset() { impl.resetEncoder(); }
    }

    private final Map<Byte, Codec> registry = new ConcurrentHashMap<>();

    public VoiceCodecAdapter() {
        register(new BuiltinImaAdpcmCodec());
    }

    public void register(Codec codec) {
        if (codec != null) {
            registry.put(codec.getCodecId(), codec);
        }
    }

    public Codec get(byte codecId) {
        return registry.get(codecId);
    }

    /**
     * Picks the best mutually supported codec for the link budget.
     * Prefers Opus on live calls if registered, Codec2 on multi-hop BLE if registered,
     * and always falls back to built-in IMA-ADPCM 8 kHz.
     */
    public Codec selectBest(boolean isMultiHopBle) {
        if (isMultiHopBle) {
            Codec c2 = registry.get(VoiceFramePacket.CODEC_CODEC2_3200);
            if (c2 != null) return c2;
        }
        Codec opus = registry.get(VoiceFramePacket.CODEC_OPUS_16K);
        if (opus != null) return opus;
        return registry.get(VoiceFramePacket.CODEC_IMA_ADPCM_8K);
    }
}
