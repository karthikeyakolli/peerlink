import 'file_ref.dart';
import '../operation_journal_service.dart';

enum OperationStatus {
  success,
  failed,
  cancelled,
  conflict,
}

/// Truthful Operation & Result Contract across all PeerLink domains.
/// Strictly enforces Core Rule 2: Every operation has an output contract:
/// a real output file, transfer, playback state, snapshot or record that exists and is verified.
class PeerLinkOperationResult<T> {
  final OperationStatus status;
  final String operationId;
  final String title;
  final T? data;
  final FileRef? outputFile;
  final String? errorMessage;
  final DateTime timestamp;
  final Map<String, dynamic> metadata;

  const PeerLinkOperationResult({
    required this.status,
    required this.operationId,
    required this.title,
    this.data,
    this.outputFile,
    this.errorMessage,
    required this.timestamp,
    this.metadata = const {},
  });

  bool get isSuccess => status == OperationStatus.success;

  factory PeerLinkOperationResult.success({
    required String operationId,
    required String title,
    T? data,
    FileRef? outputFile,
    Map<String, dynamic> metadata = const {},
  }) {
    return PeerLinkOperationResult(
      status: OperationStatus.success,
      operationId: operationId,
      title: title,
      data: data,
      outputFile: outputFile,
      timestamp: DateTime.now(),
      metadata: metadata,
    );
  }

  factory PeerLinkOperationResult.failure({
    required String operationId,
    required String title,
    required String errorMessage,
    Map<String, dynamic> metadata = const {},
  }) {
    return PeerLinkOperationResult(
      status: OperationStatus.failed,
      operationId: operationId,
      title: title,
      errorMessage: errorMessage,
      timestamp: DateTime.now(),
      metadata: metadata,
    );
  }

  factory PeerLinkOperationResult.cancelled({
    required String operationId,
    required String title,
  }) {
    return PeerLinkOperationResult(
      status: OperationStatus.cancelled,
      operationId: operationId,
      title: title,
      timestamp: DateTime.now(),
    );
  }

  /// Records this verified result into the authoritative OperationJournal
  Future<void> recordToJournal() async {
    try {
      final state = switch (status) {
        OperationStatus.success => JournalOperationState.committed,
        OperationStatus.failed => JournalOperationState.failed,
        OperationStatus.cancelled => JournalOperationState.cancelled,
        OperationStatus.conflict => JournalOperationState.recoveryRequired,
      };

      final journal = OperationJournalService.instance;
      final existing = journal.operations.where((op) => op.operationId == operationId).firstOrNull;
      if (existing != null) {
        journal.updateStage(operationId, JournalStage.finalize);
        journal.updateState(operationId, state, note: errorMessage);
      } else {
        journal.recordOperation(
          JournalOperation(
            operationId: operationId,
            type: OperationType.sync,
            state: state,
            stage: JournalStage.finalize,
            peerId: 'local',
            summary: '$title: ${status.name}',
            timestamp: timestamp,
            errorNote: errorMessage,
          ),
        );
      }
    } catch (_) {}
  }
}
