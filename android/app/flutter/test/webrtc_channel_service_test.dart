import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/webrtc_channel_service.dart';

void main() {
  group('WebRtcChannelService Candidate Engine Tests', () {
    test('gathers local host candidates and formats SDP offer/answer', () async {
      final service = WebRtcChannelService.instance;
      final candidates = await service.gatherLocalCandidates();

      expect(candidates, isNotEmpty);
      expect(candidates.first.protocol, isIn(['udp', 'tcp']));
      expect(candidates.first.type, equals('host'));
      expect(candidates.first.candidate, contains('typ host'));

      // Test SDP Offer generation
      final offer = service.createOffer(label: 'test-p2p-channel');
      expect(offer['type'], equals('offer'));
      expect(offer['sdp'], contains('webrtc-datachannel'));
      expect(offer['sdp'], contains('a=sctp-port:5000'));
      expect((offer['candidates'] as List), isNotEmpty);

      // Test SDP Answer generation
      final answer = service.createAnswer(offer);
      expect(answer['type'], equals('answer'));
      expect(answer['sdp'], contains('a=setup:active'));
      expect((answer['candidates'] as List), isNotEmpty);

      // Test diagnostic summary
      final summary = await service.getDiagnosticSummary();
      expect(summary.isDirectPeerChannelAvailable, isTrue);
      expect(summary.activeCandidatePair, isNotNull);
      expect(summary.summary, contains('WebRTC DataChannel Ready'));
    });
  });
}
