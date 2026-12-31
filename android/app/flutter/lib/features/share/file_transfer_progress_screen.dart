import 'dart:async';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/error_message_simplifier.dart';
import '../../core/node_ipc_client.dart';
import '../../core/operation_journal_service.dart';
import '../../core/platform/android_node_bridge.dart';
import '../../core/transfer/transfer_receive_policy_service.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/windows_file_dialog.dart';
import 'peerlink_send_select_view.dart';

/// Dedicated, smooth real-time File Transfer screen for BOTH Sender and Receiver.
/// Features per-file progress bars, live speed/ETA, per-file cancel (×), wakelock,
/// safe background-pop guard, optional batch filter chips (>5 files), and a
/// sticky bottom bar with `Cancel All` / `Done` and `+ Share More`.
class FileTransferProgressScreen extends StatefulWidget {
  final String peerId;
  final String peerName;
  final String transportLabel;
  final List<String> selectedPaths;
  final bool autoStart;
  final bool isIncoming;
  final String? initialTransferId;
  final VoidCallback? onFallbackManual;

  const FileTransferProgressScreen({
    super.key,
    required this.peerId,
    required this.peerName,
    required this.transportLabel,
    required this.selectedPaths,
    this.autoStart = true,
    this.isIncoming = false,
    this.initialTransferId,
    this.onFallbackManual,
  });

  static Future<void> open(
    BuildContext context, {
    required String peerId,
    required String peerName,
    required String transportLabel,
    required List<String> selectedPaths,
    bool autoStart = true,
    bool isIncoming = false,
    String? initialTransferId,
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
          isIncoming: isIncoming,
          initialTransferId: initialTransferId,
          onFallbackManual: onFallbackManual,
        ),
      ),
    );
  }

  static Future<void> openForIncoming(
    BuildContext context, {
    required String transferId,
    required String peerId,
    required String peerName,
    required String fileName,
    String transportLabel = 'Local Wi-Fi',
  }) {
    return open(
      context,
      peerId: peerId,
      peerName: peerName,
      transportLabel: transportLabel,
      selectedPaths: [fileName],
      autoStart: false,
      isIncoming: true,
      initialTransferId: transferId,
    );
  }

  @override
  State<FileTransferProgressScreen> createState() =>
      _FileTransferProgressScreenState();
}

enum _TransferPhase { preparing, transferring, completed, failed, cancelled }

enum _QueueFilter { all, active, done, failed }

class _QueuedFileEntry {
  final String pathOrName;
  final String displayName;
  _TransferPhase phase;
  double progress = 0.0;
  int bytesDone = 0;
  int bytesTotal = 0;
  String etaLabel = '';
  String? errorNote;

  _QueuedFileEntry({
    required this.pathOrName,
    required this.displayName,
    this.phase = _TransferPhase.preparing,
  });
}

class _FileTransferProgressScreenState extends State<FileTransferProgressScreen> {
  static const Color _bg = Color(0xFFF3F6FA);
  static const Color _card = Colors.white;
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _muted = Color(0xFF64748B);
  static const Color _blue = Color(0xFF1D4ED8);
  static const Color _green = Color(0xFF059669);
  static const Color _red = Color(0xFFDC2626);
  static const Color _slate = Color(0xFF64748B);

  StreamSubscription<Map<dynamic, dynamic>>? _eventSub;
  StreamSubscription<dynamic>? _desktopEventSub;
  String? _activeTransferId;
  _TransferPhase _phase = _TransferPhase.preparing;
  _QueueFilter _filter = _QueueFilter.all;
  double _progress = 0.0;
  int _bytesDone = 0;
  int _bytesTotal = 0;
  String _speedLabel = '';
  String _etaLabel = '';
  String _statusText = 'Ready to send';
  String? _errorTitle;
  String? _errorDetail;
  DateTime? _startedAt;
  DateTime? _finishedAt;
  bool _isPaused = false;
  late final List<_QueuedFileEntry> _files;

  bool get _isActive =>
      _phase == _TransferPhase.preparing || _phase == _TransferPhase.transferring;

  @override
  void initState() {
    super.initState();
    _activeTransferId = widget.initialTransferId;
    _files = widget.selectedPaths
        .map((p) => _QueuedFileEntry(
              pathOrName: p,
              displayName: _extractName(p),
              phase: widget.initialTransferId != null
                  ? _TransferPhase.transferring
                  : _TransferPhase.preparing,
            ))
        .toList();

    if (widget.isIncoming) {
      _phase = _TransferPhase.transferring;
      _statusText = 'Receiving files…';
      _startedAt = DateTime.now();
      _setWakelock(true);
    } else if (widget.initialTransferId != null) {
      _phase = _TransferPhase.transferring;
      _statusText = 'Sending files…';
      _startedAt = DateTime.now();
      _setWakelock(true);
    }

    if (PlatformCapabilities.isAndroid) {
      _eventSub = AndroidNodeBridge.instance.events.listen(_onNativeEvent);
    } else {
      _desktopEventSub = NodeIpcClient.instance.transferProgressStream.listen((p) {
        if (!mounted) return;
        final done = p.transferredBytes.toInt();
        final total = p.totalBytes.toInt();
        _onNativeEvent({
          'type': 'transferProgress',
          'transferId': p.transferId,
          'transferredBytes': done,
          'totalBytes': total,
        });
        if (total > 0 && done >= total) {
          _onNativeEvent({
            'type': 'transferCompleted',
            'transferId': p.transferId,
            'success': true,
          });
        }
      });
    }
    if (widget.autoStart &&
        !widget.isIncoming &&
        widget.initialTransferId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startTransfer(widget.selectedPaths);
      });
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _desktopEventSub?.cancel();
    _setWakelock(false);
    super.dispose();
  }

  void _setWakelock(bool enable) {
    try {
      if (enable) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    } catch (_) {}
  }

  String _extractName(String pathOrUri) {
    final normalized = pathOrUri.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    final raw = idx >= 0 ? normalized.substring(idx + 1) : normalized;
    if (raw.isEmpty) return 'File';
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }

  String _middleEllipsis(String text, {int maxChars = 34}) {
    if (text.length <= maxChars) return text;
    final dot = text.lastIndexOf('.');
    final ext = (dot > 0 && text.length - dot <= 8) ? text.substring(dot) : '';
    final keep = maxChars - ext.length - 1;
    if (keep < 8) return '${text.substring(0, maxChars - 1)}…';
    return '${text.substring(0, keep)}…$ext';
  }

  int _findEntryIndex(String? fileName) {
    if (fileName != null && fileName.isNotEmpty) {
      final clean = _extractName(fileName).toLowerCase();
      final exact = _files.indexWhere((f) => f.displayName.toLowerCase() == clean);
      if (exact != -1) return exact;
    }
    return _files.indexWhere(
      (f) =>
          f.phase == _TransferPhase.transferring ||
          f.phase == _TransferPhase.preparing,
    );
  }

  void _onNativeEvent(Map<dynamic, dynamic> event) {
    if (!mounted) return;
    final type = event['type']?.toString() ?? '';
    final txId = event['transferId']?.toString();
    if (_activeTransferId == null || txId != _activeTransferId) return;

    if (type == 'transferProgress') {
      final total = (event['totalBytes'] as num?)?.toInt() ?? 0;
      final done = (event['transferredBytes'] as num?)?.toInt() ?? 0;
      final fileName = event['fileName']?.toString();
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
              ? '~${remSec}s left'
              : '~${(remSec / 60).floor()}m ${remSec % 60}s left';
        }
      }

      setState(() {
        _phase = _TransferPhase.transferring;
        _bytesDone = done;
        _bytesTotal = total;
        _progress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
        _speedLabel = speed;
        _etaLabel = eta;
        _statusText = widget.isIncoming ? 'Receiving files…' : 'Sending files…';

        final idx = _findEntryIndex(fileName);
        if (idx >= 0) {
          final entry = _files[idx];
          entry.phase = _TransferPhase.transferring;
          entry.bytesDone = done;
          entry.bytesTotal = total;
          entry.progress = _progress;
          entry.etaLabel = eta;
        }
      });
    } else if (type == 'transferCompleted') {
      final ok = event['success'] == true;
      final err =
          event['error']?.toString() ?? event['errorMessage']?.toString() ?? '';
      final fileName = event['fileName']?.toString();
      if (ok) {
        OperationJournalService.instance.updateState(
          txId!,
          JournalOperationState.committed,
        );
        _setWakelock(false);
        setState(() {
          _phase = _TransferPhase.completed;
          _isPaused = false;
          _finishedAt = DateTime.now();
          _progress = 1.0;
          _statusText = widget.isIncoming
              ? 'All files received'
              : 'All files delivered';
          _speedLabel = '';
          _etaLabel = '';
          _errorTitle = null;
          _errorDetail = null;
          for (final f in _files) {
            if (f.phase == _TransferPhase.transferring ||
                f.phase == _TransferPhase.preparing) {
              f.phase = _TransferPhase.completed;
              f.progress = 1.0;
              f.etaLabel = '';
            }
          }
        });
      } else {
        final isCancelErr = err.toLowerCase().contains('cancel');
        final simple = ErrorMessageSimplifier.simplify(
          err.isNotEmpty ? err : 'TRANSFER_FAILED',
        );
        OperationJournalService.instance.updateState(
          txId!,
          isCancelErr
              ? JournalOperationState.cancelled
              : JournalOperationState.failed,
          note: isCancelErr ? 'Transfer cancelled' : simple.oneLineMessage,
        );
        _setWakelock(false);
        final shortErr = TransferErrorTranslator.toFriendlyMessage(
          err.isNotEmpty ? err : 'TRANSFER_FAILED',
        );
        setState(() {
          _phase =
              isCancelErr ? _TransferPhase.cancelled : _TransferPhase.failed;
          _isPaused = false;
          _finishedAt = DateTime.now();
          _statusText = isCancelErr ? 'Cancelled' : shortErr;
          _errorTitle = isCancelErr ? null : shortErr;
          _errorDetail = isCancelErr ? null : shortErr;
          _speedLabel = '';
          _etaLabel = '';
          final idx = _findEntryIndex(fileName);
          if (idx >= 0) {
            _files[idx].phase = _phase;
            _files[idx].etaLabel = '';
            _files[idx].errorNote = isCancelErr ? null : shortErr;
          }
          for (final f in _files) {
            if (f.phase == _TransferPhase.transferring ||
                f.phase == _TransferPhase.preparing) {
              f.phase = _phase;
              f.etaLabel = '';
            }
          }
        });
      }
    }
  }

  Future<void> _startTransfer(List<String> paths) async {
    if (paths.isEmpty) {
      setState(() {
        _phase = _TransferPhase.failed;
        _errorTitle = 'No files selected';
        _errorDetail = 'Pick at least one file before starting a transfer.';
        _statusText = 'No files selected';
      });
      return;
    }

    _setWakelock(true);
    setState(() {
      _phase = _TransferPhase.preparing;
      _isPaused = false;
      _progress = 0.0;
      _bytesDone = 0;
      _bytesTotal = 0;
      _speedLabel = '';
      _etaLabel = '';
      _errorTitle = null;
      _errorDetail = null;
      _finishedAt = null;
      _statusText = 'Connecting to ${widget.peerName}…';
      _startedAt = DateTime.now();
    });

    try {
      String transferId;
      if (PlatformCapabilities.isAndroid) {
        transferId = await AndroidNodeBridge.instance.initiateSend(
          targetPeerId: widget.peerId,
          contentUris: paths,
        );
      } else {
        final resp = await NodeIpcClient.instance.initiateSend(
          targetPeerId: widget.peerId,
          sourcePaths: paths,
        );
        transferId = resp.transferId;
      }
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
              '${paths.length} ${paths.length == 1 ? 'file' : 'files'} to ${widget.peerName}',
          bytesTransferred: 0,
          totalBytes: 0,
          timestamp: DateTime.now(),
        ),
      );
      if (mounted && _phase == _TransferPhase.preparing) {
        setState(() {
          _phase = _TransferPhase.transferring;
          _statusText = 'Sending files…';
          for (final f in _files) {
            if (f.phase == _TransferPhase.preparing) {
              f.phase = _TransferPhase.transferring;
            }
          }
        });
      }
    } catch (e) {
      _setWakelock(false);
      if (!mounted) return;
      final shortErr = TransferErrorTranslator.toFriendlyMessage(e.toString());
      setState(() {
        _phase = _TransferPhase.failed;
        _statusText = shortErr;
        _errorTitle = shortErr;
        _errorDetail = shortErr;
        for (final f in _files) {
          if (f.phase == _TransferPhase.preparing ||
              f.phase == _TransferPhase.transferring) {
            f.phase = _TransferPhase.failed;
            f.errorNote = shortErr;
          }
        }
      });
    }
  }

  Future<void> _sendMoreFiles() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const Text(
                'Share More Files',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.grid_view_rounded, color: _blue),
                title: const Text('PeerLink Categories',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text(
                    'Photos, videos (with thumbnails), audio & docs'),
                onTap: () => Navigator.of(ctx).pop('gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.folder_open_rounded, color: _green),
                title: const Text('System File Picker',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Browse any folder on your device'),
                onTap: () => Navigator.of(ctx).pop('system'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    List<String> picked = const [];
    if (choice == 'gallery') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PeerLinkSendSelectView(
            onPeerSelectCompleted: (paths) {
              picked = paths;
              Navigator.of(context).pop();
            },
          ),
        ),
      );
    } else {
      picked = await WindowsFileDialog.pickFiles(
        title: 'Select more files to share with ${widget.peerName}',
      );
    }
    if (picked.isEmpty || !mounted) return;

    final newEntries = picked
        .where((p) => p.isNotEmpty)
        .map((p) => _QueuedFileEntry(
              pathOrName: p,
              displayName: _extractName(p),
              phase: _TransferPhase.preparing,
            ))
        .toList();
    if (newEntries.isEmpty) return;

    setState(() {
      _files.addAll(newEntries);
    });
    await _startTransfer(picked);
  }

  void _cancelSingleFile(_QueuedFileEntry entry) {
    final activeRemaining = _files
        .where((f) =>
            f != entry &&
            (f.phase == _TransferPhase.preparing ||
                f.phase == _TransferPhase.transferring))
        .length;
    setState(() {
      entry.phase = _TransferPhase.cancelled;
      entry.etaLabel = '';
    });
    if (activeRemaining == 0) {
      _cancelAll();
    }
  }

  void _cancelAll() {
    final roleLabel = widget.isIncoming ? 'receiver' : 'sender';
    final txId = _activeTransferId;
    if (txId != null && txId.isNotEmpty) {
      if (PlatformCapabilities.isAndroid) {
        unawaited(AndroidNodeBridge.instance.cancelTransfer(
          transferId: txId,
          reason: 'Cancelled by $roleLabel',
        ));
      } else if (NodeIpcClient.instance.isAuthenticated) {
        unawaited(
          NodeIpcClient.instance
              .cancelTransfer(txId, reason: 'Cancelled by $roleLabel')
              .then<void>((_) {}, onError: (Object _) {}),
        );
      }
      OperationJournalService.instance.updateState(
        txId,
        JournalOperationState.cancelled,
        note: 'Cancelled by $roleLabel',
      );
    }
    _setWakelock(false);
    setState(() {
      _phase = _TransferPhase.cancelled;
      _isPaused = false;
      _finishedAt = DateTime.now();
      _statusText = 'Transfer cancelled';
      _speedLabel = '';
      _etaLabel = '';
      for (final f in _files) {
        if (f.phase == _TransferPhase.preparing ||
            f.phase == _TransferPhase.transferring) {
          f.phase = _TransferPhase.cancelled;
          f.etaLabel = '';
        }
      }
    });
  }

  Future<void> _togglePauseResume() async {
    if (!_isActive) return;
    final txId = _activeTransferId;
    final nextPaused = !_isPaused;

    if (!PlatformCapabilities.isAndroid &&
        txId != null &&
        txId.isNotEmpty &&
        NodeIpcClient.instance.isAuthenticated) {
      try {
        if (nextPaused) {
          await NodeIpcClient.instance.pauseTransfer(txId, reason: 'User paused');
        } else {
          await NodeIpcClient.instance.resumeTransfer(txId);
        }
      } on StateError {
        if (!mounted) return;
        setState(() {
          _statusText = 'Cannot pause or resume while offline';
        });
        return;
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _statusText = nextPaused
              ? 'Could not pause transfer'
              : 'Could not resume transfer';
        });
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _isPaused = nextPaused;
      _statusText = _isPaused
          ? 'Paused'
          : (widget.isIncoming ? 'Receiving files…' : 'Sending files…');
      if (_isPaused) {
        _speedLabel = '';
        _etaLabel = '';
      }
    });
  }

  Future<bool> _confirmPop() async {
    if (!_isActive) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Transfer still running',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text(
          'Leave this screen and keep the transfer running in the background, or cancel it?',
          style: TextStyle(fontSize: 13.5, color: _muted),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop(false);
              _cancelAll();
            },
            child: const Text('Cancel Transfer',
                style: TextStyle(color: _red, fontWeight: FontWeight.w700)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keep Running'),
          ),
        ],
      ),
    );
    return leave == true;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Color _accentColor() {
    switch (_phase) {
      case _TransferPhase.completed:
        return _green;
      case _TransferPhase.failed:
        return _red;
      case _TransferPhase.cancelled:
        return _slate;
      case _TransferPhase.preparing:
      case _TransferPhase.transferring:
        return _blue;
    }
  }

  IconData _fileTypeIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp')) {
      return Icons.image_rounded;
    }
    if (lower.endsWith('.mp4') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm')) {
      return Icons.movie_rounded;
    }
    if (lower.endsWith('.mp3') ||
        lower.endsWith('.m4a') ||
        lower.endsWith('.wav') ||
        lower.endsWith('.flac')) {
      return Icons.audio_file_rounded;
    }
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf_rounded;
    if (lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z')) {
      return Icons.folder_zip_rounded;
    }
    return Icons.insert_drive_file_rounded;
  }

  Color _colorForPhase(_TransferPhase p) {
    switch (p) {
      case _TransferPhase.completed:
        return _green;
      case _TransferPhase.failed:
        return _red;
      case _TransferPhase.cancelled:
        return _slate;
      case _TransferPhase.transferring:
      case _TransferPhase.preparing:
        return _blue;
    }
  }

  List<_QueuedFileEntry> get _visibleFiles {
    switch (_filter) {
      case _QueueFilter.active:
        return _files
            .where((f) =>
                f.phase == _TransferPhase.preparing ||
                f.phase == _TransferPhase.transferring)
            .toList();
      case _QueueFilter.done:
        return _files
            .where((f) => f.phase == _TransferPhase.completed)
            .toList();
      case _QueueFilter.failed:
        return _files
            .where((f) =>
                f.phase == _TransferPhase.failed ||
                f.phase == _TransferPhase.cancelled)
            .toList();
      case _QueueFilter.all:
        return _files;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColor();
    final doneCount =
        _files.where((f) => f.phase == _TransferPhase.completed).length;
    final elapsedSec = (_startedAt != null && _finishedAt != null)
        ? (_finishedAt!.difference(_startedAt!).inMilliseconds / 1000.0)
            .clamp(0.1, 86400.0)
        : null;
    final visible = _visibleFiles;

    return PopScope(
      canPop: !_isActive,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final allow = await _confirmPop();
        if (allow && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _card,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 4,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isIncoming
                    ? 'Receiving from ${widget.peerName}'
                    : 'Sending to ${widget.peerName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: widget.transportLabel,
                    child: Icon(
                      widget.transportLabel.toLowerCase().contains('blue')
                          ? Icons.bluetooth_rounded
                          : Icons.wifi_rounded,
                      size: 14,
                      color: widget.transportLabel.toLowerCase().contains('blue')
                          ? const Color(0xFF4338CA)
                          : _blue,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '$doneCount/${_files.length}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _muted),
                  ),
                ],
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Hero Overall Progress Card
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _phase == _TransferPhase.completed
                          ? _green.withValues(alpha: 0.35)
                          : (_phase == _TransferPhase.failed
                              ? _red.withValues(alpha: 0.35)
                              : _border),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              child: Text(
                                _statusText,
                                key: ValueKey(_statusText),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            '${(_progress * 100).round()}%',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: _phase == _TransferPhase.completed
                              ? 1.0
                              : (_phase == _TransferPhase.preparing &&
                                      _progress == 0
                                  ? null
                                  : _progress),
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            _bytesTotal > 0
                                ? '${_formatBytes(_bytesDone)} / ${_formatBytes(_bytesTotal)}'
                                : '$doneCount / ${_files.length} files',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _muted,
                            ),
                          ),
                          const Spacer(),
                          if (_phase == _TransferPhase.completed &&
                              elapsedSec != null)
                            Text(
                              'Done in ${elapsedSec.toStringAsFixed(elapsedSec < 10 ? 1 : 0)}s',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _green,
                              ),
                            )
                          else if (_speedLabel.isNotEmpty ||
                              _etaLabel.isNotEmpty)
                            Text(
                              [_speedLabel, _etaLabel]
                                  .where((s) => s.isNotEmpty)
                                  .join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _muted,
                              ),
                            ),
                        ],
                      ),
                      if (_phase == _TransferPhase.failed &&
                          _errorDetail != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(12),
                            border:
                                Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Text(
                            _errorDetail!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Filter Chips (shown only when batch > 5 files)
              if (_files.length > 5)
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: _QueueFilter.values.map((f) {
                      final selected = _filter == f;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            f.name[0].toUpperCase() + f.name.substring(1),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: selected ? _blue : _muted,
                            ),
                          ),
                          selected: selected,
                          onSelected: (_) => setState(() => _filter = f),
                          selectedColor: const Color(0xFFEFF6FF),
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: selected
                                ? const Color(0xFFBFDBFE)
                                : _border,
                          ),
                          showCheckmark: false,
                        ),
                      );
                    }).toList(),
                  ),
                ),

              const SizedBox(height: 6),

              // Per-File Live Queue List
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _border),
                    ),
                    child: visible.isEmpty
                        ? const Center(
                            child: Text(
                              'No files match this filter.',
                              style: TextStyle(fontSize: 13, color: _muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: visible.length,
                            separatorBuilder: (_, __) => const Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 14,
                              color: Color(0xFFF1F5F9),
                            ),
                            itemBuilder: (_, idx) {
                              final entry = visible[idx];
                              final color = _colorForPhase(entry.phase);
                              final isFileActive =
                                  entry.phase == _TransferPhase.preparing ||
                                      entry.phase ==
                                          _TransferPhase.transferring;
                              final subtitle = entry.phase ==
                                      _TransferPhase.completed
                                  ? '${entry.bytesTotal > 0 ? '${_formatBytes(entry.bytesTotal)} · ' : ''}Delivered'
                                  : (entry.phase == _TransferPhase.cancelled
                                      ? 'Cancelled'
                                      : (entry.phase == _TransferPhase.failed
                                          ? (entry.errorNote ?? 'Failed')
                                          : [
                                              if (entry.bytesTotal > 0)
                                                '${_formatBytes(entry.bytesDone)} / ${_formatBytes(entry.bytesTotal)}',
                                              if (entry.etaLabel.isNotEmpty)
                                                entry.etaLabel
                                              else if (entry.phase ==
                                                  _TransferPhase.preparing)
                                                'Waiting…'
                                              else
                                                '${(entry.progress * 100).round()}%',
                                            ].join(' · ')));

                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        _fileTypeIcon(entry.displayName),
                                        color: color,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _middleEllipsis(entry.displayName),
                                            maxLines: 1,
                                            overflow: TextOverflow.clip,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: _ink,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            child: LinearProgressIndicator(
                                              minHeight: 4,
                                              value: entry.phase ==
                                                      _TransferPhase.completed
                                                  ? 1.0
                                                  : (entry.phase ==
                                                              _TransferPhase
                                                                  .preparing &&
                                                          entry.progress == 0
                                                      ? null
                                                      : entry.progress),
                                              backgroundColor:
                                                  const Color(0xFFE2E8F0),
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                      color),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: entry.phase ==
                                                      _TransferPhase.failed
                                                  ? _red
                                                  : _muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    if (isFileActive)
                                      IconButton(
                                        key: Key('cancel_file_$idx'),
                                        tooltip: 'Cancel file',
                                        icon: const Icon(Icons.close_rounded,
                                            size: 19, color: _muted),
                                        onPressed: () =>
                                            _cancelSingleFile(entry),
                                      )
                                    else if (entry.phase ==
                                        _TransferPhase.failed)
                                      IconButton(
                                        tooltip: 'Retry file',
                                        icon: const Icon(Icons.refresh_rounded,
                                            size: 19, color: _blue),
                                        onPressed: () =>
                                            _startTransfer([entry.pathOrName]),
                                      )
                                    else if (entry.phase ==
                                        _TransferPhase.completed)
                                      const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: Icon(Icons.check_circle_rounded,
                                            size: 20, color: _green),
                                      )
                                    else
                                      const Padding(
                                        padding: EdgeInsets.all(8),
                                        child: Icon(Icons.cancel_rounded,
                                            size: 20, color: _slate),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ),

              // Sticky Bottom Action Bar: Cancel All / Done  +  Share More
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                decoration: const BoxDecoration(
                  color: _card,
                  border: Border(top: BorderSide(color: _border)),
                ),
                child: Row(
                  children: [
                    if (_isActive) ...[
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            key: const Key('transfer_pause_resume_button'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _blue,
                              side: const BorderSide(color: Color(0xFFBFDBFE)),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            onPressed: _togglePauseResume,
                            icon: Icon(
                              _isPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              size: 18,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _isPaused ? 'Resume' : 'Pause',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: _isActive
                            ? OutlinedButton(
                                key: const Key('transfer_cancel_button'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _red,
                                  side: const BorderSide(
                                      color: Color(0xFFFCA5A5)),
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                                onPressed: _cancelAll,
                                child: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Cancel All',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              )
                            : (_phase == _TransferPhase.failed
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _blue,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    onPressed: () => _startTransfer(
                                      _files.map((f) => f.pathOrName).toList(),
                                    ),
                                    child: const Text(
                                      'Retry',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  )
                                : OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _ink,
                                      side: const BorderSide(color: _border),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    child: const Text(
                                      'Done',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  )),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          key: const Key('transfer_send_more_button'),
                          onPressed: _sendMoreFiles,
                          icon: const Icon(Icons.add_rounded, size: 19),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Share More',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: _blue,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
