import 'dart:async';
import 'operation_journal_service.dart';
import 'received_files_service.dart';

/// Lightweight global reactive sync bus for PeerLink UI screens.
///
/// Solves stale-state issues where screens only loaded once inside `initState()`
/// and forced users to press Back and re-open a screen after transfers,
/// permission changes, deletions, or OS background/foreground transitions.
class AppLiveSyncService {
  AppLiveSyncService._();

  static final AppLiveSyncService instance = AppLiveSyncService._();

  final StreamController<void> _filesChangedController =
      StreamController<void>.broadcast();
  final StreamController<void> _journalChangedController =
      StreamController<void>.broadcast();
  final StreamController<void> _peersChangedController =
      StreamController<void>.broadcast();
  final StreamController<void> _appResumedController =
      StreamController<void>.broadcast();
  final StreamController<int> _tabSelectedController =
      StreamController<int>.broadcast();

  DateTime? _lastResumeEmit;
  DateTime? _lastJournalReload;

  Stream<void> get filesChanged => _filesChangedController.stream;
  Stream<void> get journalChanged => _journalChangedController.stream;
  Stream<void> get peersChanged => _peersChangedController.stream;
  Stream<void> get appResumed => _appResumedController.stream;
  Stream<int> get tabSelected => _tabSelectedController.stream;

  /// Broadcasts that local or received files changed (transfer complete, delete, rename, copy).
  void notifyFilesChanged() {
    ReceivedFilesService.instance.notifyChanged();
    if (!_filesChangedController.isClosed) {
      _filesChangedController.add(null);
    }
  }

  /// Broadcasts that transfer journal records changed and reloads authoritative native state.
  Future<void> notifyJournalChanged({bool reloadNative = true}) async {
    if (reloadNative) {
      final now = DateTime.now();
      if (_lastJournalReload == null ||
          now.difference(_lastJournalReload!).inMilliseconds >= 350) {
        _lastJournalReload = now;
        try {
          await OperationJournalService.instance.reloadAuthoritativeJournal();
        } catch (_) {}
      }
    }
    if (!_journalChangedController.isClosed) {
      _journalChangedController.add(null);
    }
  }

  /// Broadcasts that nearby/paired peer records changed.
  void notifyPeersChanged() {
    if (!_peersChangedController.isClosed) {
      _peersChangedController.add(null);
    }
  }

  /// Broadcasts when the app returns to foreground (debounced to prevent bursts).
  void notifyAppResumed() {
    final now = DateTime.now();
    if (_lastResumeEmit != null &&
        now.difference(_lastResumeEmit!).inMilliseconds < 500) {
      return;
    }
    _lastResumeEmit = now;
    if (!_appResumedController.isClosed) {
      _appResumedController.add(null);
    }
    // Refresh shared authoritative stores automatically on foreground resume.
    notifyFilesChanged();
    unawaited(notifyJournalChanged(reloadNative: true));
  }

  /// Broadcasts whenever the user navigates to a shell tab index.
  void notifyTabSelected(int index) {
    if (!_tabSelectedController.isClosed) {
      _tabSelectedController.add(index);
    }
  }

  /// Handles raw events from `AndroidNodeBridge.instance.events`.
  void handleNativeEvent(Map<dynamic, dynamic> event) {
    final type = (event['type'] ?? event['event'] ?? '').toString();
    switch (type) {
      case 'transferCompleted':
      case 'incomingTransferCompleted':
      case 'incomingFileReceived':
      case 'fileReceived':
        notifyFilesChanged();
        unawaited(notifyJournalChanged(reloadNative: true));
        break;
      case 'transferFailed':
      case 'transferCancelled':
      case 'transferStarted':
      case 'incomingOffer':
        unawaited(notifyJournalChanged(reloadNative: true));
        break;
      case 'peerDiscovered':
      case 'peerLost':
      case 'discoveryUpdated':
      case 'btPaired':
      case 'pairingCompleted':
        notifyPeersChanged();
        break;
      default:
        break;
    }
  }
}
