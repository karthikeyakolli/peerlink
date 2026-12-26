import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/mesh_chat_service.dart';

/// Live Mesh Topology Radar grounded strictly in real discovered/connected runtime peers.
class MeshRadarScreen extends StatefulWidget {
  const MeshRadarScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MeshRadarScreen()),
    );
  }

  @override
  State<MeshRadarScreen> createState() => _MeshRadarScreenState();
}

class _MeshRadarScreenState extends State<MeshRadarScreen> {
  final _service = MeshChatService.instance;
  List<MeshPeerRecord> _peers = MeshChatService.instance.currentPeers;
  MeshStatus _status = MeshChatService.instance.currentStatus;
  StreamSubscription<List<MeshPeerRecord>>? _peersSub;
  StreamSubscription<MeshStatus>? _statusSub;

  @override
  void initState() {
    super.initState();
    _peersSub = _service.peersStream.listen((p) {
      if (mounted) setState(() => _peers = p);
    });
    _statusSub = _service.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _service.refreshAll();
  }

  @override
  void dispose() {
    _peersSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Mesh Radar', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _status.isRunning
                  ? '${_peers.length} real peers in range · ${_status.connectedPeerCount} connected'
                  : 'Mesh stopped — start Mesh Chat to scan real peers',
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
          ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: CustomPaint(
                    painter: _MeshTopologyPainter(
                      localName: _status.localDisplayName.isEmpty ? 'This Device' : _status.localDisplayName,
                      peers: _peers,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legendDot(const Color(0xFF1D4ED8), 'PeerLink Native'),
                const SizedBox(width: 16),
                _legendDot(const Color(0xFF0F766E), 'Bitchat Compat'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
      ],
    );
  }
}

class _MeshTopologyPainter extends CustomPainter {
  final String localName;
  final List<MeshPeerRecord> peers;

  _MeshTopologyPainter({required this.localName, required this.peers});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) * 0.44;

    final ringPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final factor in [0.38, 0.68, 1.0]) {
      canvas.drawCircle(center, maxR * factor, ringPaint);
    }

    for (var i = 0; i < peers.length; i++) {
      final p = peers[i];
      final angle = (2 * math.pi * i) / math.max(1, peers.length) - math.pi / 2;
      final distFactor = p.isConnected ? 0.52 : 0.85;
      final pos = Offset(center.dx + math.cos(angle) * maxR * distFactor, center.dy + math.sin(angle) * maxR * distFactor);
      final color = p.protocol == MeshProtocolFamily.bitchatCompat
          ? const Color(0xFF0F766E)
          : const Color(0xFF1D4ED8);

      final edgePaint = Paint()
        ..color = p.isConnected ? color.withValues(alpha: 0.7) : const Color(0xFF94A3B8).withValues(alpha: 0.35)
        ..strokeWidth = p.isConnected ? 2.2 : 1.1;
      canvas.drawLine(center, pos, edgePaint);

      canvas.drawCircle(pos, 16, Paint()..color = color);
      final tp = TextPainter(
        text: TextSpan(
          text: p.name.length > 10 ? '${p.name.substring(0, 10)}…' : p.name,
          style: const TextStyle(color: Color(0xFF0F172A), fontSize: 10, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy + 19));
    }

    canvas.drawCircle(center, 22, Paint()..color = const Color(0xFF0F172A));
    final selfTp = TextPainter(
      text: const TextSpan(
        text: 'YOU',
        style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    selfTp.paint(canvas, Offset(center.dx - selfTp.width / 2, center.dy - selfTp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _MeshTopologyPainter oldDelegate) =>
      oldDelegate.peers != peers || oldDelegate.localName != localName;
}
