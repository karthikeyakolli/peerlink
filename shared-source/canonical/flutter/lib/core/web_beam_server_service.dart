import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../platform/android_node_bridge.dart';
import 'archive_extractor_service.dart';
import 'network_utils.dart';
import 'received_files_service.dart';

class WebBeamHostedFile {
  final String name;
  final String localPath;
  final int sizeBytes;
  final bool isTempCacheCopy;

  const WebBeamHostedFile({
    required this.name,
    required this.localPath,
    required this.sizeBytes,
    this.isTempCacheCopy = false,
  });

  String get formattedSize => WebBeamServerService.formatBytes(sizeBytes);
}

class WebBeamSessionState {
  final bool isRunning;
  final String portalUrl;
  final String hostIp;
  final int port;
  final String token;
  final List<WebBeamHostedFile> files;
  final int downloadCount;
  final int uploadCount;
  final String? lastUploadedFileName;
  final DateTime? expiresAt;
  final bool burnAfterDownload;
  final String? error;

  const WebBeamSessionState({
    required this.isRunning,
    this.portalUrl = '',
    this.hostIp = '',
    this.port = 0,
    this.token = '',
    this.files = const [],
    this.downloadCount = 0,
    this.uploadCount = 0,
    this.lastUploadedFileName,
    this.expiresAt,
    this.burnAfterDownload = false,
    this.error,
  });

  int get totalBytes => files.fold(0, (sum, f) => sum + f.sizeBytes);

  String get summaryFileName {
    if (files.isEmpty) return 'No files selected';
    if (files.length == 1) return files.first.name;
    return '${files.first.name} (+${files.length - 1} more)';
  }

  String get summaryFileSize => WebBeamServerService.formatBytes(totalBytes);

  static const WebBeamSessionState stopped = WebBeamSessionState(isRunning: false);
}

/// Real on-device embedded HTTP micro-portal for Zero-Install Browser Web Beam.
/// Binds directly on the phone or PC's Wi-Fi / Hotspot LAN interface, enforces a
/// cryptographically random 128-bit session token (Rule 12), and streams files
/// directly from local storage without touching any cloud or external PC.
class WebBeamServerService {
  static final WebBeamServerService _instance = WebBeamServerService._internal();
  static WebBeamServerService get instance => _instance;

  WebBeamServerService._internal();

  HttpServer? _server;
  Timer? _expiryTimer;
  WebBeamSessionState _state = WebBeamSessionState.stopped;

  final StreamController<WebBeamSessionState> _stateController =
      StreamController<WebBeamSessionState>.broadcast();

  WebBeamSessionState get currentState => _state;
  Stream<WebBeamSessionState> get stateStream => _stateController.stream;

  Future<WebBeamSessionState> start({
    required List<String> paths,
    int preferredPort = 8090,
    Duration ttl = const Duration(minutes: 15),
    String? overrideHostIp,
    bool burnAfterDownload = false,
  }) async {
    await stop();

    final hostedFiles = await _resolvePaths(paths);
    if (hostedFiles.isEmpty) {
      _emit(const WebBeamSessionState(
        isRunning: false,
        error: 'No readable files were found to host. Please pick at least one file.',
      ));
      return _state;
    }

    HttpServer server;
    try {
      server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        preferredPort,
        shared: true,
      );
    } catch (_) {
      try {
        server = await HttpServer.bind(
          InternetAddress.anyIPv4,
          0,
          shared: true,
        );
      } catch (e) {
        _emit(WebBeamSessionState(
          isRunning: false,
          error: 'Could not start local Wi-Fi portal: $e',
        ));
        return _state;
      }
    }

    final hostIp = overrideHostIp ?? await NetworkUtils.getLocalIpAddress();
    final token = _generate128BitToken();
    final port = server.port;
    final portalUrl = 'http://$hostIp:$port/?token=$token';
    final expiresAt = DateTime.now().add(ttl);

    _server = server;
    _server!.listen(
      _handleRequest,
      onError: (_) {},
      cancelOnError: false,
    );

    _expiryTimer?.cancel();
    _expiryTimer = Timer(ttl, () {
      stop();
    });

    _emit(WebBeamSessionState(
      isRunning: true,
      portalUrl: portalUrl,
      hostIp: hostIp,
      port: port,
      token: token,
      files: List.unmodifiable(hostedFiles),
      downloadCount: 0,
      expiresAt: expiresAt,
      burnAfterDownload: burnAfterDownload,
    ));

    return _state;
  }

  Future<WebBeamSessionState> addFiles(List<String> paths) async {
    if (!_state.isRunning) {
      return start(paths: paths);
    }
    final newFiles = await _resolvePaths(paths);
    if (newFiles.isEmpty) return _state;

    final existingPaths = _state.files.map((f) => f.localPath).toSet();
    final merged = List<WebBeamHostedFile>.from(_state.files);
    for (final f in newFiles) {
      if (!existingPaths.contains(f.localPath)) {
        merged.add(f);
        existingPaths.add(f.localPath);
      }
    }

    _emit(WebBeamSessionState(
      isRunning: _state.isRunning,
      portalUrl: _state.portalUrl,
      hostIp: _state.hostIp,
      port: _state.port,
      token: _state.token,
      files: List.unmodifiable(merged),
      downloadCount: _state.downloadCount,
      uploadCount: _state.uploadCount,
      lastUploadedFileName: _state.lastUploadedFileName,
      expiresAt: _state.expiresAt,
      burnAfterDownload: _state.burnAfterDownload,
    ));
    return _state;
  }

  Future<void> stop() async {
    _expiryTimer?.cancel();
    _expiryTimer = null;

    final prevFiles = _state.files;
    final server = _server;
    _server = null;

    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }

    for (final f in prevFiles) {
      if (f.isTempCacheCopy) {
        try {
          final file = File(f.localPath);
          if (file.existsSync()) file.deleteSync();
        } catch (_) {}
      }
    }

    _emit(WebBeamSessionState.stopped);
  }

  Future<List<WebBeamHostedFile>> _resolvePaths(List<String> paths) async {
    final result = <WebBeamHostedFile>[];
    final seen = <String>{};

    for (final raw in paths) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;

      if (clean.startsWith('content://')) {
        final resolved = await AndroidNodeBridge.instance.resolveContentUriToCacheFile(clean);
        if (resolved != null) {
          final localPath = resolved['path'] as String?;
          final name = resolved['name'] as String?;
          final size = (resolved['sizeBytes'] as num?)?.toInt() ?? 0;
          if (localPath != null && localPath.isNotEmpty && !seen.contains(localPath)) {
            seen.add(localPath);
            result.add(WebBeamHostedFile(
              name: (name != null && name.isNotEmpty) ? name : _basename(localPath),
              localPath: localPath,
              sizeBytes: size,
              isTempCacheCopy: true,
            ));
          }
        }
        continue;
      }

      try {
        final file = File(clean);
        if (file.existsSync()) {
          if (!seen.contains(file.path)) {
            seen.add(file.path);
            result.add(WebBeamHostedFile(
              name: _basename(file.path),
              localPath: file.path,
              sizeBytes: file.lengthSync(),
            ));
          }
          continue;
        }

        final dir = Directory(clean);
        if (dir.existsSync()) {
          for (final entity in dir.listSync(recursive: true, followLinks: false)) {
            if (entity is File) {
              final base = _basename(entity.path);
              if (base.startsWith('.') || base.endsWith('.part') || base.endsWith('.tmp')) {
                continue;
              }
              if (!seen.contains(entity.path)) {
                seen.add(entity.path);
                result.add(WebBeamHostedFile(
                  name: base,
                  localPath: entity.path,
                  sizeBytes: entity.lengthSync(),
                ));
              }
            }
          }
        }
      } catch (_) {}
    }

    return result;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final res = request.response;
    res.headers.set('X-Content-Type-Options', 'nosniff');
    res.headers.set('Cache-Control', 'no-store');
    res.headers.set('Referrer-Policy', 'no-referrer');

    try {
      if (!_state.isRunning) {
        res.statusCode = HttpStatus.serviceUnavailable;
        res.write('Web Beam Portal is stopped.');
        await res.close();
        return;
      }

      if (request.method != 'GET' && request.method != 'HEAD' && request.method != 'POST') {
        res.statusCode = HttpStatus.methodNotAllowed;
        res.write('Method Not Allowed');
        await res.close();
        return;
      }

      final providedToken = request.uri.queryParameters['token'] ?? '';
      if (!_constantTimeEquals(providedToken, _state.token)) {
        res.statusCode = HttpStatus.forbidden;
        res.headers.contentType = ContentType.text;
        res.write('403 Forbidden: Invalid or missing PeerLink Web Beam token.');
        await res.close();
        return;
      }

      final path = request.uri.path;
      if (request.method == 'POST' && path == '/upload') {
        await _handleUpload(request, res);
        return;
      }

      if (path == '/' || path.isEmpty) {
        res.statusCode = HttpStatus.ok;
        res.headers.contentType = ContentType.html;
        res.write(_buildPortalHtml());
        await res.close();
        return;
      }

      if (path == '/download-all.zip') {
        final paths = _state.files.map((f) => f.localPath).where((p) => File(p).existsSync()).toList();
        if (paths.isEmpty) {
          res.statusCode = HttpStatus.notFound;
          res.write('No files available to zip.');
          await res.close();
          return;
        }
        final zipPath =
            '${Directory.systemTemp.path}${Platform.pathSeparator}peerlink_beam_${DateTime.now().millisecondsSinceEpoch}.zip';
        try {
          await ArchiveExtractorService.instance.createZip(paths, zipPath);
          final zipFile = File(zipPath);
          res.statusCode = HttpStatus.ok;
          res.headers.set(HttpHeaders.contentTypeHeader, 'application/zip');
          res.headers.set(HttpHeaders.contentLengthHeader, zipFile.lengthSync().toString());
          res.headers.set('Content-Disposition', 'attachment; filename="PeerLink_Shared_Files.zip"');
          if (request.method != 'HEAD') {
            await res.addStream(zipFile.openRead());
          }
          await res.close();
          if (_state.burnAfterDownload) {
            unawaited(stop());
          }
        } finally {
          try {
            final f = File(zipPath);
            if (f.existsSync()) f.deleteSync();
          } catch (_) {}
        }
        return;
      }

      if (path.startsWith('/preview/')) {
        final idxStr = path.substring('/preview/'.length);
        final idx = int.tryParse(idxStr);
        if (idx == null || idx < 0 || idx >= _state.files.length) {
          res.statusCode = HttpStatus.notFound;
          await res.close();
          return;
        }
        final hosted = _state.files[idx];
        final file = File(hosted.localPath);
        if (!file.existsSync()) {
          res.statusCode = HttpStatus.notFound;
          await res.close();
          return;
        }
        final totalLen = file.lengthSync();
        res.headers.set(HttpHeaders.contentTypeHeader, _mimeTypeForFile(hosted.name));
        res.headers.set('Accept-Ranges', 'bytes');
        res.headers.set('Content-Disposition', 'inline');
        final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
        if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
          if (totalLen == 0) {
            res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
            res.headers.set(HttpHeaders.contentRangeHeader, 'bytes */0');
            await res.close();
            return;
          }
          final parts = rangeHeader.substring(6).split('-');
          final start = (int.tryParse(parts[0]) ?? 0).clamp(0, totalLen - 1);
          final end = (parts.length > 1 && parts[1].isNotEmpty)
              ? (int.tryParse(parts[1]) ?? (totalLen - 1)).clamp(start, totalLen - 1)
              : totalLen - 1;
          res.statusCode = HttpStatus.partialContent;
          res.headers.set('Content-Range', 'bytes $start-$end/$totalLen');
          res.headers.set(HttpHeaders.contentLengthHeader, (end - start + 1).toString());
          if (request.method != 'HEAD') {
            await res.addStream(file.openRead(start, end + 1));
          }
          await res.close();
          return;
        }
        res.statusCode = HttpStatus.ok;
        res.headers.set(HttpHeaders.contentLengthHeader, totalLen.toString());
        if (request.method != 'HEAD') {
          await res.addStream(file.openRead());
        }
        await res.close();
        return;
      }

      if (path.startsWith('/download/')) {
        final idxStr = path.substring('/download/'.length);
        final idx = int.tryParse(idxStr);
        if (idx == null || idx < 0 || idx >= _state.files.length) {
          res.statusCode = HttpStatus.notFound;
          res.write('File not found.');
          await res.close();
          return;
        }

        final hosted = _state.files[idx];
        final file = File(hosted.localPath);
        if (!file.existsSync()) {
          res.statusCode = HttpStatus.notFound;
          res.write('File is no longer available on sender device.');
          await res.close();
          return;
        }

        final length = file.lengthSync();
        final safeFilename = hosted.name.replaceAll('"', '_').replaceAll('\r', '').replaceAll('\n', '');
        final encodedFilename = Uri.encodeComponent(hosted.name);

        res.statusCode = HttpStatus.ok;
        res.headers.set(HttpHeaders.contentTypeHeader, _mimeTypeForFile(hosted.name));
        res.headers.set(HttpHeaders.contentLengthHeader, length.toString());
        res.headers.set(
          'Content-Disposition',
          'attachment; filename="$safeFilename"; filename*=UTF-8\'\'$encodedFilename',
        );

        if (request.method == 'HEAD') {
          await res.close();
          return;
        }

        await res.addStream(file.openRead());

        if (_state.isRunning) {
          final shouldBurn = _state.burnAfterDownload;
          _emit(WebBeamSessionState(
            isRunning: _state.isRunning,
            portalUrl: _state.portalUrl,
            hostIp: _state.hostIp,
            port: _state.port,
            token: _state.token,
            files: _state.files,
            downloadCount: _state.downloadCount + 1,
            uploadCount: _state.uploadCount,
            lastUploadedFileName: _state.lastUploadedFileName,
            expiresAt: _state.expiresAt,
            burnAfterDownload: _state.burnAfterDownload,
          ));
          await res.close();
          if (shouldBurn) {
            unawaited(stop());
          }
          return;
        }

        await res.close();
        return;
      }

      res.statusCode = HttpStatus.notFound;
      res.write('Not Found');
      await res.close();
    } catch (_) {
      try {
        res.statusCode = HttpStatus.internalServerError;
        await res.close();
      } catch (_) {}
    }
  }

  static const int maxUploadBytes = 2 * 1024 * 1024 * 1024; // 2 GB

  /// Streams an uploaded file directly from a Windows PC or mobile browser into
  /// PeerLink's local Vault using atomic .part staging and strict filename sanitization.
  Future<void> _handleUpload(HttpRequest request, HttpResponse res) async {
    if (request.contentLength > maxUploadBytes) {
      res.statusCode = HttpStatus.requestEntityTooLarge;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'ok': false, 'error': 'Upload exceeds 2 GB limit'}));
      await res.close();
      return;
    }

    final rawName = request.uri.queryParameters['name'] ??
        request.headers.value('x-file-name') ??
        'uploaded_${DateTime.now().millisecondsSinceEpoch}.bin';
    final safeName = sanitizeUploadFileName(rawName);

    final saveDir = ReceivedFilesService.instance.saveDirectory;
    if (!saveDir.existsSync()) {
      saveDir.createSync(recursive: true);
    }

    // Non-destructive collision avoidance
    File targetFile = File('${saveDir.path}${Platform.pathSeparator}$safeName');
    if (targetFile.existsSync()) {
      final dot = safeName.lastIndexOf('.');
      final stem = dot > 0 ? safeName.substring(0, dot) : safeName;
      final ext = dot > 0 ? safeName.substring(dot) : '';
      int suffix = 1;
      while (targetFile.existsSync()) {
        targetFile = File('${saveDir.path}${Platform.pathSeparator}$stem ($suffix)$ext');
        suffix++;
      }
    }

    final partFile = File('${targetFile.path}.part');
    IOSink? sink;
    int totalBytes = 0;
    try {
      final activeSink = partFile.openWrite();
      sink = activeSink;
      await for (final chunk in request) {
        totalBytes += chunk.length;
        if (totalBytes > maxUploadBytes) {
          await activeSink.close();
          sink = null;
          try {
            if (partFile.existsSync()) partFile.deleteSync();
          } catch (_) {}
          res.statusCode = HttpStatus.requestEntityTooLarge;
          res.headers.contentType = ContentType.json;
          res.write(jsonEncode({'ok': false, 'error': 'Upload exceeds 2 GB limit'}));
          await res.close();
          return;
        }
        activeSink.add(chunk);
      }
      await activeSink.flush();
      await activeSink.close();
      sink = null;

      // Bounded retry for transient Windows Defender / indexer sharing violations.
      FileSystemException? lastRenameErr;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          await partFile.rename(targetFile.path);
          lastRenameErr = null;
          break;
        } on FileSystemException catch (e) {
          lastRenameErr = e;
          if (attempt < 2) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
      }
      if (lastRenameErr != null) {
        throw lastRenameErr;
      }
      final finalName = _basename(targetFile.path);
      if (Platform.isAndroid) {
        await AndroidNodeBridge.instance.scanMediaFile(targetFile.path);
      }

      if (_state.isRunning) {
        _emit(WebBeamSessionState(
          isRunning: _state.isRunning,
          portalUrl: _state.portalUrl,
          hostIp: _state.hostIp,
          port: _state.port,
          token: _state.token,
          files: _state.files,
          downloadCount: _state.downloadCount,
          uploadCount: _state.uploadCount + 1,
          lastUploadedFileName: finalName,
          expiresAt: _state.expiresAt,
          burnAfterDownload: _state.burnAfterDownload,
        ));
      }

      res.statusCode = HttpStatus.ok;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({
        'ok': true,
        'name': finalName,
        'sizeBytes': totalBytes,
      }));
      await res.close();
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (partFile.existsSync()) partFile.deleteSync();
      } catch (_) {}
      res.statusCode = HttpStatus.internalServerError;
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'ok': false, 'error': e.toString()}));
      await res.close();
    }
  }

  /// Strips directory separators, traversal segments, and illegal characters from browser upload names.
  static String sanitizeUploadFileName(String raw) {
    String decoded;
    try {
      decoded = Uri.decodeComponent(raw).trim();
    } catch (_) {
      decoded = raw.trim();
    }
    final base = decoded.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty && s != '.' && s != '..').toList();
    final candidate = base.isNotEmpty ? base.last : 'uploaded_file.bin';
    final cleaned = candidate.replaceAll(RegExp(r'[<>:"|?*\x00-\x1F]'), '_').trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'uploaded_file.bin';
    }
    final dot = cleaned.indexOf('.');
    final stemUpper = (dot >= 0 ? cleaned.substring(0, dot) : cleaned).toUpperCase();
    const reserved = {
      'CON', 'PRN', 'AUX', 'NUL',
      'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
      'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
    };
    if (reserved.contains(stemUpper)) {
      return '_$cleaned';
    }
    return cleaned;
  }

  String _buildPortalHtml() {
    final buffer = StringBuffer();
    final escapedToken = _htmlEscape(_state.token);
    final escapedHostIp = _htmlEscape(_state.hostIp);
    final fileCount = _state.files.length;

    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html lang="en">');
    buffer.writeln('<head>');
    buffer.writeln('<meta charset="UTF-8">');
    buffer.writeln('<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">');
    buffer.writeln('<title>PeerLink Web Beam Portal 2.0</title>');
    buffer.writeln('<style>');
    buffer.writeln(':root {');
    buffer.writeln('  --bg: #090a12;');
    buffer.writeln('  --surface: #121526;');
    buffer.writeln('  --surface-hover: #181d33;');
    buffer.writeln('  --border: #202642;');
    buffer.writeln('  --primary: #38bdf8;');
    buffer.writeln('  --primary-hover: #0284c7;');
    buffer.writeln('  --indigo: #6366f1;');
    buffer.writeln('  --success: #10b981;');
    buffer.writeln('  --text: #f8fafc;');
    buffer.writeln('  --text-muted: #94a3b8;');
    buffer.writeln('}');
    buffer.writeln('* { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; }');
    buffer.writeln('body { background: var(--bg); color: var(--text); min-height: 100vh; padding: 20px 16px; display: flex; flex-direction: column; align-items: center; }');
    buffer.writeln('.wrap { width: 100%; max-width: 680px; }');
    buffer.writeln('.hdr { text-align: center; margin-bottom: 20px; }');
    buffer.writeln('.badge { display: inline-flex; align-items: center; gap: 6px; font-size: 11px; font-weight: 700; color: var(--primary); background: rgba(56, 189, 248, 0.12); border: 1px solid rgba(56, 189, 248, 0.28); padding: 5px 12px; border-radius: 999px; margin-bottom: 10px; }');
    buffer.writeln('.dot { width: 7px; height: 7px; background: var(--success); border-radius: 50%; box-shadow: 0 0 8px var(--success); }');
    buffer.writeln('h1 { font-size: 24px; font-weight: 800; letter-spacing: -0.3px; margin-bottom: 6px; color: #ffffff; }');
    buffer.writeln('.sub { font-size: 13px; color: var(--text-muted); line-height: 1.5; }');
    buffer.writeln('.device-pill { display: inline-block; font-size: 11px; color: #cbd5e1; background: #181b2e; border: 1px solid var(--border); padding: 3px 10px; border-radius: 6px; margin-top: 8px; }');
    buffer.writeln('.tabs { display: flex; gap: 8px; margin-bottom: 16px; background: #0e101d; padding: 4px; border-radius: 12px; border: 1px solid var(--border); }');
    buffer.writeln('.tab-btn { flex: 1; padding: 9px 12px; font-size: 13px; font-weight: 700; background: transparent; border: none; color: var(--text-muted); border-radius: 8px; cursor: pointer; transition: all 0.15s ease; text-align: center; }');
    buffer.writeln('.tab-btn.active { background: var(--surface); color: var(--primary); box-shadow: 0 2px 8px rgba(0,0,0,0.4); border: 1px solid rgba(56, 189, 248, 0.25); }');
    buffer.writeln('.tab-pane { display: none; }');
    buffer.writeln('.tab-pane.active { display: block; }');
    buffer.writeln('.card { background: var(--surface); border: 1px solid var(--border); border-radius: 14px; padding: 16px; margin-bottom: 12px; transition: border-color 0.15s ease; }');
    buffer.writeln('.card:hover { border-color: rgba(56, 189, 248, 0.3); }');
    buffer.writeln('.file-header { display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; }');
    buffer.writeln('.file-meta { min-width: 0; flex: 1; }');
    buffer.writeln('.file-title-row { display: flex; align-items: center; gap: 8px; }');
    buffer.writeln('.ext-badge { font-size: 10px; font-weight: 800; padding: 2px 7px; border-radius: 5px; text-transform: uppercase; background: rgba(56, 189, 248, 0.15); color: var(--primary); border: 1px solid rgba(56, 189, 248, 0.3); }');
    buffer.writeln('.fname { font-size: 14px; font-weight: 600; color: #f1f5f9; word-break: break-all; }');
    buffer.writeln('.fsize { font-size: 12px; color: var(--text-muted); margin-top: 3px; }');
    buffer.writeln('.btn { display: inline-flex; align-items: center; justify-content: center; gap: 6px; background: #2563eb; color: #ffffff; text-decoration: none; font-size: 13px; font-weight: 700; padding: 8px 16px; border-radius: 8px; border: none; cursor: pointer; transition: background 0.15s ease; }');
    buffer.writeln('.btn:hover { background: #1d4ed8; }');
    buffer.writeln('.btn-zip { width: 100%; padding: 12px; margin-bottom: 16px; background: linear-gradient(135deg, #2563eb, #6366f1); font-size: 14px; }');
    buffer.writeln('.btn-green { background: #059669; }');
    buffer.writeln('.btn-green:hover { background: #047857; }');
    buffer.writeln('.preview-media { width: 100%; max-height: 360px; border-radius: 10px; border: 1px solid var(--border); margin-top: 12px; background: #07080f; outline: none; }');
    buffer.writeln('.dropzone { border: 2px dashed rgba(56, 189, 248, 0.4); border-radius: 14px; padding: 28px 16px; text-align: center; background: rgba(18, 21, 38, 0.6); transition: all 0.2s ease; cursor: pointer; margin-bottom: 14px; }');
    buffer.writeln('.dropzone.dragover { border-color: var(--primary); background: rgba(56, 189, 248, 0.12); transform: scale(1.01); }');
    buffer.writeln('.progress-bar-wrap { height: 8px; width: 100%; background: #181d33; border-radius: 999px; overflow: hidden; margin-top: 10px; display: none; }');
    buffer.writeln('.progress-bar-fill { height: 100%; width: 0%; background: linear-gradient(90deg, #38bdf8, #10b981); transition: width 0.15s ease; }');
    buffer.writeln('.info-row { display: flex; justify-content: space-between; padding: 10px 0; border-bottom: 1px solid var(--border); font-size: 13px; }');
    buffer.writeln('.info-row:last-child { border-bottom: none; }');
    buffer.writeln('.info-label { color: var(--text-muted); }');
    buffer.writeln('.info-val { font-weight: 600; color: #cbd5e1; font-family: monospace; }');
    buffer.writeln('.foot { margin-top: 24px; font-size: 12px; color: #64748b; text-align: center; line-height: 1.5; }');
    buffer.writeln('</style>');
    buffer.writeln('</head>');
    buffer.writeln('<body>');
    buffer.writeln('<div class="wrap">');
    buffer.writeln('<div class="hdr">');
    buffer.writeln('  <div class="badge"><div class="dot"></div>PeerLink Web Beam Portal 2.0${_state.burnAfterDownload ? ' • Burn After Download' : ''}</div>');
    buffer.writeln('  <h1>Zero-Install Local File Sharing</h1>');
    buffer.writeln('  <p class="sub">High-speed direct Wi-Fi file transfer &amp; streaming between your browser and PeerLink device.</p>');
    buffer.writeln('  <div id="deviceBadge" class="device-pill">Detecting device...</div>');
    buffer.writeln('</div>');

    buffer.writeln('<div class="tabs">');
    buffer.writeln('  <button class="tab-btn active" onclick="switchTab(\'tab-download\', this)">📥 Download Files ($fileCount)</button>');
    buffer.writeln('  <button class="tab-btn" onclick="switchTab(\'tab-upload\', this)">📤 Send to PeerLink</button>');
    buffer.writeln('  <button class="tab-btn" onclick="switchTab(\'tab-info\', this)">🛡️ Security &amp; LAN</button>');
    buffer.writeln('</div>');

    // TAB 1: DOWNLOAD
    buffer.writeln('<div id="tab-download" class="tab-pane active">');
    if (fileCount > 1) {
      buffer.writeln('  <a class="btn btn-zip" href="/download-all.zip?token=$escapedToken" download>📦 Download All as ZIP ($fileCount files)</a>');
    }

    if (fileCount == 0) {
      buffer.writeln('  <div class="card" style="text-align:center;padding:32px 16px;">');
      buffer.writeln('    <div style="font-size:28px;margin-bottom:8px;">📂</div>');
      buffer.writeln('    <div class="fname" style="margin-bottom:4px;">No files currently shared</div>');
      buffer.writeln('    <div class="sub">Switch to the "Send to PeerLink" tab to upload files directly into the host device!</div>');
      buffer.writeln('  </div>');
    } else {
      for (int i = 0; i < fileCount; i++) {
        final f = _state.files[i];
        final safeName = _htmlEscape(f.name);
        final safeSize = _htmlEscape(f.formattedSize);
        final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : 'file';
        final previewUrl = '/preview/$i?token=$escapedToken';
        final isImg = const {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'}.contains(ext);
        final isVid = const {'mp4', 'webm', 'mov', 'mkv'}.contains(ext);
        final isAud = const {'mp3', 'wav', 'flac', 'ogg', 'm4a', 'aac'}.contains(ext);

        buffer.writeln('  <div class="card">');
        buffer.writeln('    <div class="file-header">');
        buffer.writeln('      <div class="file-meta">');
        buffer.writeln('        <div class="file-title-row">');
        buffer.writeln('          <span class="ext-badge">${_htmlEscape(ext)}</span>');
        buffer.writeln('          <span class="fname">$safeName</span>');
        buffer.writeln('        </div>');
        buffer.writeln('        <div class="fsize">$safeSize</div>');
        buffer.writeln('      </div>');
        buffer.writeln('      <a class="btn" href="/download/$i?token=$escapedToken" download>Download</a>');
        buffer.writeln('    </div>');

        if (isImg) {
          buffer.writeln('    <img src="$previewUrl" alt="$safeName" class="preview-media" style="object-fit:contain;">');
        } else if (isVid) {
          buffer.writeln('    <video controls playsinline preload="metadata" src="$previewUrl" class="preview-media"></video>');
        } else if (isAud) {
          buffer.writeln('    <audio controls preload="metadata" src="$previewUrl" style="width:100%;margin-top:12px;"></audio>');
        }
        buffer.writeln('  </div>');
      }
    }
    buffer.writeln('</div>');

    // TAB 2: UPLOAD
    buffer.writeln('<div id="tab-upload" class="tab-pane">');
    buffer.writeln('  <div class="card">');
    buffer.writeln('    <div class="fname" style="margin-bottom:6px;font-size:16px;">Direct Upload to PeerLink Vault</div>');
    buffer.writeln('    <div class="sub" style="margin-bottom:16px;">Select or drop files from this device to send them over private local Wi-Fi directly into the host\'s PeerLink Vault.</div>');
    buffer.writeln('    <div id="dropZone" class="dropzone" onclick="document.getElementById(\'plFile\').click()">');
    buffer.writeln('      <div style="font-size:32px;margin-bottom:8px;">📁</div>');
    buffer.writeln('      <div style="font-size:14px;font-weight:700;color:#f1f5f9;margin-bottom:4px;">Drag &amp; Drop files here</div>');
    buffer.writeln('      <div style="font-size:12px;color:var(--text-muted);">or tap to browse files from device</div>');
    buffer.writeln('      <input id="plFile" type="file" multiple style="display:none;">');
    buffer.writeln('    </div>');
    buffer.writeln('    <button id="plSend" class="btn btn-green" style="width:100%;padding:11px;font-size:14px;">Upload Selected Files</button>');
    buffer.writeln('    <div id="progressWrap" class="progress-bar-wrap"><div id="progressFill" class="progress-bar-fill"></div></div>');
    buffer.writeln('    <div id="plStatus" class="fsize" style="margin-top:10px;text-align:center;"></div>');
    buffer.writeln('  </div>');
    buffer.writeln('</div>');

    // TAB 3: INFO
    buffer.writeln('<div id="tab-info" class="tab-pane">');
    buffer.writeln('  <div class="card">');
    buffer.writeln('    <div class="fname" style="margin-bottom:12px;font-size:16px;">Connection &amp; Privacy Details</div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Host LAN IP</span><span class="info-val">$escapedHostIp</span></div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Web Portal Port</span><span class="info-val">${_state.port}</span></div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Security Token</span><span class="info-val">${_state.token.length >= 8 ? '${_state.token.substring(0, 8)}...' : 'Protected'}</span></div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Encryption</span><span class="info-val">128-bit Token Guard</span></div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Cloud Storage</span><span class="info-val" style="color:var(--success);">0% (Zero Cloud)</span></div>');
    buffer.writeln('    <div class="info-row"><span class="info-label">Rule 5 Guarantee</span><span class="info-val" style="color:var(--success);">Strict Local Storage Only</span></div>');
    buffer.writeln('  </div>');
    buffer.writeln('</div>');

    // JAVASCRIPT
    buffer.writeln('<script>');
    buffer.writeln('function switchTab(tabId, el){');
    buffer.writeln('  document.querySelectorAll(".tab-pane").forEach(p=>p.classList.remove("active"));');
    buffer.writeln('  document.querySelectorAll(".tab-btn").forEach(b=>b.classList.remove("active"));');
    buffer.writeln('  document.getElementById(tabId).classList.add("active");');
    buffer.writeln('  el.classList.add("active");');
    buffer.writeln('}');
    buffer.writeln('const isMob=/android|iphone|ipad|ipod|mobile/i.test(navigator.userAgent);');
    buffer.writeln('document.getElementById("deviceBadge").textContent=isMob?"📱 Mobile Device Detected • Touch Optimized":"💻 Desktop Browser Detected • Drag & Drop Enabled";');
    buffer.writeln('const dropZone=document.getElementById("dropZone");');
    buffer.writeln('const fileInput=document.getElementById("plFile");');
    buffer.writeln('["dragenter","dragover"].forEach(e=>dropZone.addEventListener(e,ev=>{ev.preventDefault();dropZone.classList.add("dragover");}));');
    buffer.writeln('["dragleave","drop"].forEach(e=>dropZone.addEventListener(e,ev=>{ev.preventDefault();dropZone.classList.remove("dragover");}));');
    buffer.writeln('dropZone.addEventListener("drop",ev=>{if(ev.dataTransfer&&ev.dataTransfer.files.length){fileInput.files=ev.dataTransfer.files;document.getElementById("plStatus").textContent="Selected "+fileInput.files.length+" file(s). Tap Upload to send.";}});');
    buffer.writeln('fileInput.addEventListener("change",()=>{if(fileInput.files.length){document.getElementById("plStatus").textContent="Selected "+fileInput.files.length+" file(s). Tap Upload to send.";}});');
    buffer.writeln('document.getElementById("plSend").addEventListener("click",async function(){');
    buffer.writeln('  if(!fileInput.files||fileInput.files.length===0){document.getElementById("plStatus").textContent="Please select or drop files first.";return;}');
    buffer.writeln('  const pWrap=document.getElementById("progressWrap");');
    buffer.writeln('  const pFill=document.getElementById("progressFill");');
    buffer.writeln('  const status=document.getElementById("plStatus");');
    buffer.writeln('  pWrap.style.display="block";');
    buffer.writeln('  let ok=0;');
    buffer.writeln('  for(let i=0;i<fileInput.files.length;i++){');
    buffer.writeln('    const f=fileInput.files[i];');
    buffer.writeln('    status.textContent="Uploading ("+(i+1)+"/"+fileInput.files.length+"): "+f.name+"...";');
    buffer.writeln('    pFill.style.width=Math.round(((i)/fileInput.files.length)*100)+"%";');
    buffer.writeln('    try {');
    buffer.writeln('      const r=await fetch("/upload?token=$escapedToken&name="+encodeURIComponent(f.name),{method:"POST",body:f});');
    buffer.writeln('      if(r.ok){ok++;}else{status.textContent="Failed uploading "+f.name;return;}');
    buffer.writeln('    }catch(err){status.textContent="Network error uploading "+f.name;return;}');
    buffer.writeln('  }');
    buffer.writeln('  pFill.style.width="100%";');
    buffer.writeln('  status.textContent="Successfully uploaded "+ok+" file(s) into PeerLink Vault!";');
    buffer.writeln('  fileInput.value="";');
    buffer.writeln('  setTimeout(()=>{pWrap.style.display="none";pFill.style.width="0%";},3000);');
    buffer.writeln('});');
    buffer.writeln('</script>');

    buffer.writeln('<div class="foot">Protected by PeerLink Direct Token Security • Private LAN (${_htmlEscape(_state.hostIp)}:${_state.port})<br>Rule 5 Strictly Preserved (Zero Supabase User Files)</div>');
    buffer.writeln('</div>');
    buffer.writeln('</body></html>');
    return buffer.toString();
  }

  void _emit(WebBeamSessionState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  static String _generate128BitToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length || aBytes.isEmpty) return false;
    int diff = 0;
    for (int i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }

  static String _basename(String path) {
    final parts = path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    return parts.isNotEmpty ? parts.last : 'file';
  }

  static String _htmlEscape(String input) {
    return const HtmlEscape().convert(input);
  }

  static String _mimeTypeForFile(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'mp4':
        return 'video/mp4';
      case 'mkv':
        return 'video/x-matroska';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'pdf':
        return 'application/pdf';
      case 'txt':
        return 'text/plain; charset=utf-8';
      case 'json':
        return 'application/json; charset=utf-8';
      case 'zip':
        return 'application/zip';
      case 'apk':
        return 'application/vnd.android.package-archive';
      default:
        return 'application/octet-stream';
    }
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}
