import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/error_message_simplifier.dart';
import '../../core/operation_journal_service.dart';
import '../../core/platform/android_node_bridge.dart';

/// Dedicated, clutter-free screen for active file transfers (especially
/// QR auto-transfers where zero manual transport selection is needed).
class FileTransferProgressScreen extends StatefulWidget {
  final String peerId;
  final String peerName;
  final String transportLabel;
  final List<String> selectedPaths;
  final bool autoStart;
  final VoidCallback? onFallbackManual;

  const FileTransferProgressScreen({
    super.key,
    required this.peerId,
    required this.peerName,
    required this.transportLabel,
    required this.selectedPaths,
    this.autoStart = true,
    this.onFallbackManual,
  });

  static Future<void> open(
    BuildContext context, {
    required String peerId,
    required String peerName,
    required String transportLabel,
    required List<String> selectedPaths,
    bool autoStart = true,
    VoidCallback? onFallbackManual,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileTransferProgressScreen(
          peerId: peerId,
          peerName: peerName,
          transportLabel: transportLabel,
          selectedPaths: selectedPaths,
          autoStart: autoStart,
          onFallbackManual: onFallbackManual,
        ),
      ),
    );
  }

  @override
  State<FileTransferProgressScreen> createState() =>
      _FileTransferProgressScreenState();
}

enum _TransferPhase { preparing, transferring, completed, failed, cancelled }

class _FileTransferProgressScreenState extends State<FileTransferProgressScreen> {
  StreamSubscription<Map<dynamic, dynamic>>? _eventSub;
  String? _activeTransferId;
  _TransferPhase _phase = _TransferPhase.preparing;
  double _progress = 0.0;
  int _bytesDone = 0;
  int _bytesTotal = 0;
  String _speedLabel = '';
  String _etaLabel = '';
  String _statusText = 'Ready to send';
  String? _errorTitle;
  String? _errorDetail;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    _eventSub = AndroidNodeBridge.instance.events.listen(_onNativeEvent);
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startTransfer();
      });
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }

  void _onNativeEvent(Map<dynamic, dynamic> event) {
    if (!mounted) return;
    final type = event['type']?.toString() ?? '';
    final txId = event['transferId']?.toString();
    if (_activeTransferId == null || txId != _activeTransferId) return;

    if (type == 'transferProgress') {
      final total = (event['totalBytes'] as num?)?.toInt() ?? 0;
      final done = (event['transferredBytes'] as num?)?.toInt() ?? 0;
      OperationJournalService.instance.updateProgress(txId!, done, total);

      final started = _startedAt ?? DateTime.now();
      final elapsedSec =
          DateTime.now().difference(started).inMilliseconds / 1000.0;
      String speed = '';
      String eta = '';
      if (elapsedSec > 0.2 && done > 0) {
        final bps = done / elapsedSec;
        final mbps = bps / (1024 * 1024);
        speed = mbps >= 1.0
            ? '${mbps.toStringAsFixed(1)} MB/s'
            : '${(bps / 1024).toStringAsFixed(0)} KB/s';
        if (total > done && bps > 1) {
          final remSec = ((total - done) / bps).round();
          eta = remSec < 60
              ? '${remSec}s left'
              : '${(remSec / 60).floor()}m ${remSec % 60}s left';
        }
      }

      setState(() {
        _phase = _TransferPhase.transferring;
        _bytesDone = done;
        _bytesTotal = total;
        _progress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
        _speedLabel = speed;
        _etaLabel = eta;
        _statusText = 'Sending files…';
      });
    } else if (type == 'transferCompleted') {
      final ok = event['success'] == true;
      final err = event['error']?.toString() ?? '';
      if (ok) {
        OperationJournalService.instance.updateState(
          txId!,
          JournalOperationState.committed,
        );
        setState(() {
          _phase = _TransferPhase.completed;
          _progress = 1.0;
          _statusText = 'All files delivered';
          _speedLabel = '';
          _etaLabel = '';
          _errorTitle = null;
          _errorDetail = null;
        });
      } else {
        final simple = ErrorMessageSimplifier.simplify(
          err.isNotEmpty ? err : 'TRANSFER_FAILED',
        );
        OperationJournalService.instance.updateState(
          txId!,
          JournalOperationState.failed,
          note: simple.oneLineMessage,
        );
        setState(() {
          _phase = _TransferPhase.failed;
          _statusText = simple.title;
          _errorTitle = simple.title;
          _errorDetail = simple.oneLineMessage;
        });
      }
    }
  }

  Future<void> _startTransfer() async {
    if (widget.selectedPaths.isEmpty) {
      setState(() {
        _phase = _TransferPhase.failed;
        _errorTitle = 'No files selected';
        _errorDetail = 'Pick at least one file before starting a transfer.';
        _statusText = 'No files selected';
      });
      return;
    }

    setState(() {
      _phase = _TransferPhase.preparing;
      _progress = 0.0;
      _bytesDone = 0;
      _bytesTotal = 0;
      _speedLabel = '';
      _etaLabel = '';
      _errorTitle = null;
      _errorDetail = null;
      _statusText = 'Connecting to ${widget.peerName}…';
      _startedAt = DateTime.now();
    });

    try {
      final transferId = await AndroidNodeBridge.instance.initiateSend(
        targetPeerId: widget.peerId,
        contentUris: widget.selectedPaths,
      );
      if (transferId.isEmpty) {
        throw Exception('Receiver did not accept or transfer could not start');
      }
      _activeTransferId = transferId;
      OperationJournalService.instance.recordOperation(
        JournalOperation(
          operationId: transferId,
          type: OperationType.send,
          state: JournalOperationState.executing,
          stage: JournalStage.execute,
          peerId: widget.peerId,
          summary:
              '${widget.selectedPaths.length} ${widget.selectedPaths.length == 1 ? 'file' : 'files'} to ${widget.peerName}',
          bytesTransferred: 0,
          totalBytes: 0,
          timestamp: DateTime.now(),
        ),
      );
      if (mounted && _phase == _TransferPhase.preparing) {
        setState(() {
          _phase = _TransferPhase.transferring;
          _statusText = 'Sending files…';
        });
      }
    } catch (e) {
      if (!mounted) return;
      final simple = ErrorMessageSimplifier.simplify(e.toString());
      setState(() {
        _phase = _TransferPhase.failed;
        _statusText = simple.title;
        _errorTitle = simple.title;
        _errorDetail = simple.oneLineMessage;
      });
    }
  }

  void _cancel() {
    _eventSub?.cancel();
    _eventSub = null;
    if (_activeTransferId != null) {
      OperationJournalService.instance.updateState(
        _activeTransferId!,
        JournalOperationState.cancelled,
        note: 'Cancelled by sender',
      );
    }
    setState(() {
      _phase = _TransferPhase.cancelled;
      _statusText = 'Transfer cancelled';
    });
    if (mounted) Navigator.of(context).pop();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final fileCount = widget.selectedPaths.length;
    final fileLabel = fileCount == 1 ? '1 file' : '$fileCount files';
    final isDone = _phase == _TransferPhase.completed;
    final isFailed = _phase == _TransferPhase.failed;
    final accent = isDone
        ? const Color(0xFF059669)
        : (isFailed ? const Color(0xFFDC2626) : const Color(0xFF1D4ED8));

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'File Transfer',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Clean Recipient Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: Icon(
                        Icons.devices_rounded,
                        color: accent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${widget.transportLabel} · $fileLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Progress Ring
              SizedBox(
                width: 180,
                height: 180,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 180,
                      height: 180,
                      child: CircularProgressIndicator(
                        value: isDone
                            ? 1.0
                            : (_phase == _TransferPhase.preparing &&
                                    _progress == 0
                                ? null
                                : _progress),
                        strokeWidth: 10,
                        backgroundColor: const Color(0xFFE2E8F0),
                        valueColor: AlwaysStoppedAnimation<Color>(accent),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isDone)
                          Icon(Icons.check_circle_rounded,
                              size: 48, color: accent)
                        else if (isFailed)
                          Icon(Icons.error_rounded, size: 48, color: accent)
                        else
                          Text(
                            '${(_progress * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        if (_bytesTotal > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${_formatBytes(_bytesDone)} / ${_formatBytes(_bytesTotal)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                _statusText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              if (_speedLabel.isNotEmpty || _etaLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  [_speedLabel, _etaLabel]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
              if (isFailed && _errorDetail != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_errorTitle != null)
                        Text(
                          _errorTitle!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        _errorDetail!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF7F1D1D),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              // Action Buttons
              if (isDone)
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              else if (isFailed) ...[
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1D4ED8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: _startTransfer,
                    child: const Text(
                      'Retry Transfer',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                if (widget.onFallbackManual != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onFallbackManual?.call();
                      },
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      child: const Text('Try Manual Connection'),
                    ),
                  ),
                ],
              ] else
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    onPressed: _cancel,
                    child: const Text(
                      'Cancel Transfer',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

