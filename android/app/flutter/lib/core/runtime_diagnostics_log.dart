import 'package:flutter/foundation.dart';

enum DiagnosticsLevel { info, warning, error }

class DiagnosticsEntry {
  final DateTime timestamp;
  final DiagnosticsLevel level;
  final String tag;
  final String message;

  const DiagnosticsEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
  });

  String formatShort() {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    final lvl = level.name.toUpperCase();
    return '[$hh:$mm:$ss][$lvl][$tag] $message';
  }
}

/// Lightweight in-memory ring-buffer logger for field diagnostics.
/// Never logs private keys, tokens, or user file contents.
class RuntimeDiagnosticsLog extends ChangeNotifier {
  RuntimeDiagnosticsLog._();
  static final RuntimeDiagnosticsLog instance = RuntimeDiagnosticsLog._();

  static const int maxEntries = 120;
  final List<DiagnosticsEntry> _entries = [];

  List<DiagnosticsEntry> get entries => List.unmodifiable(_entries);

  String? get lastErrorMessage {
    for (var i = _entries.length - 1; i >= 0; i--) {
      if (_entries[i].level == DiagnosticsLevel.error) {
        return _entries[i].message;
      }
    }
    return null;
  }

  void info(String tag, String message) =>
      _record(DiagnosticsLevel.info, tag, message);

  void warn(String tag, String message) =>
      _record(DiagnosticsLevel.warning, tag, message);

  void error(String tag, String message) =>
      _record(DiagnosticsLevel.error, tag, message);

  void _record(DiagnosticsLevel level, String tag, String message) {
    final entry = DiagnosticsEntry(
      timestamp: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
    );
    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
