import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/camera/document_camera_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../core/document_studio/services/scan_session_manager.dart';
import '../../design_system/colors/peerlink_colors.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/windows_file_dialog.dart';
import 'document_crop_view.dart';
import 'document_reader_view.dart';

/// Full-Screen Document Scanner with Real Hardware Camera (Windows webcams & Android cameras),
/// Multi-Page Scanning, Perspective Alignment Guides, Preset Modes (Document, ID Card, Book, Receipt),
/// Torch/Flash controls, Camera Switching, and Leak-Free Session Storage Management.
class DocumentScannerView extends StatefulWidget {
  final VoidCallback? onCompleted;

  const DocumentScannerView({super.key, this.onCompleted});

  @override
  State<DocumentScannerView> createState() => _DocumentScannerViewState();
}

class _DocumentScannerViewState extends State<DocumentScannerView> with WidgetsBindingObserver {
  final DocumentStudioService _studio = DocumentStudioService.instance;
  final DocumentCameraService _cameraService = DocumentCameraService.instance;
  final ScanSessionManager _sessionManager = ScanSessionManager.instance;

  late DocumentProject _project;
  late ScanSession _session;

  DocScanPresetMode _activePreset = DocScanPresetMode.document;
  bool _isAutoCapture = false;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _session = _sessionManager.createSession();
    _project = _studio.createNewProject(
      title: 'Scanned Document',
      presetMode: _activePreset,
    );

    _cameraService.addListener(_onCameraUpdate);
    _cameraService.initialize();
  }

  void _onCameraUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _cameraService.pauseCamera();
    } else if (state == AppLifecycleState.resumed) {
      _cameraService.resumeCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraService.removeListener(_onCameraUpdate);
    _cameraService.releaseCamera();
    super.dispose();
  }

  Future<void> _handleClose() async {
    if (_project.pages.isNotEmpty) {
      final shouldDiscard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Discard Scan Session?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: Text(
            'You have ${_project.pageCount} unsaved scanned page(s). Exiting now will discard these captures and clean up temporary storage.',
            style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Continue Scanning'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard & Exit'),
            ),
          ],
        ),
      );

      if (shouldDiscard != true) return;
    }

    // Safely delete all temporary capture files for this session
    await _sessionManager.cancelSession(_session.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _project.pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleClose();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Live Camera Preview / Viewfinder
              _buildCameraViewfinder(),

              // 2. Top Control Bar (Close, Torch, Switch Camera, Auto-Capture)
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: _buildTopControls(),
              ),

              // 3. Bottom Control Area (Presets + Shutter + Review)
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPresetSelector(),
                    const SizedBox(height: 16),
                    _buildShutterBar(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraViewfinder() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth * 0.86;
        final h = _activePreset == DocScanPresetMode.idCardFrontBack
            ? w * 0.63
            : constraints.maxHeight * 0.62;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Real Camera Preview Background
            if (_cameraService.isReady && _cameraService.controller != null)
              Center(
                child: GestureDetector(
                  onTapDown: (details) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null) {
                      final local = details.localPosition;
                      final offset = Offset(local.dx / box.size.width, local.dy / box.size.height);
                      _cameraService.setFocusPoint(offset);
                    }
                  },
                  child: AspectRatio(
                    aspectRatio: _cameraService.controller!.value.aspectRatio,
                    child: CameraPreview(_cameraService.controller!),
                  ),
                ),
              )
            else
              _buildCameraFallbackState(constraints),

            // Viewfinder Target Brackets Overlay
            Center(
              child: SizedBox(
                width: w,
                height: h,
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: PeerLinkColors.verifiedGreen.withValues(alpha: 0.8), width: 2),
                        color: Colors.transparent,
                      ),
                    ),
                    ..._buildCornerAccents(w, h),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _activePreset.guidanceText,
                          style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCameraFallbackState(BoxConstraints constraints) {
    final status = _cameraService.status;

    if (status == CameraLifecycleStatus.initializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            SizedBox(height: 14),
            Text('Initializing Camera...', style: TextStyle(color: Colors.white70, fontSize: 13)),
          ],
        ),
      );
    }

    if (status == CameraLifecycleStatus.permissionDenied) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(32),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_outlined, color: Color(0xFFFBBF24), size: 44),
              const SizedBox(height: 12),
              const Text(
                'Camera Access Required',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              const Text(
                'PeerLink requires camera permission to scan physical documents and receipts.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: PeerLinkColors.primaryBlue),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Grant & Retry'),
                onPressed: () => _cameraService.initialize(forceReinitialize: true),
              ),
            ],
          ),
        ),
      );
    }

    // No physical camera or test mode fallback
    return Center(
      child: Container(
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 44),
            const SizedBox(height: 12),
            const Text(
              'No Physical Camera Detected',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            const Text(
              'You can import document photos directly from your files or capture a clean template.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white38),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.photo_library_outlined, size: 16),
                  label: const Text('Import Image'),
                  onPressed: _importFromGallery,
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: PeerLinkColors.primaryBlue),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Retry Camera'),
                  onPressed: () => _cameraService.initialize(forceReinitialize: true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildCornerAccents(double w, double h) {
    return [
      Positioned(
        top: 0,
        left: 0,
        child: Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Colors.white, width: 3), left: BorderSide(color: Colors.white, width: 3)),
          ),
        ),
      ),
      Positioned(
        top: 0,
        right: 0,
        child: Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Colors.white, width: 3), right: BorderSide(color: Colors.white, width: 3)),
          ),
        ),
      ),
      Positioned(
        bottom: 0,
        left: 0,
        child: Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Colors.white, width: 3), left: BorderSide(color: Colors.white, width: 3)),
          ),
        ),
      ),
      Positioned(
        bottom: 0,
        right: 0,
        child: Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Colors.white, width: 3), right: BorderSide(color: Colors.white, width: 3)),
          ),
        ),
      ),
    ];
  }

  Widget _buildTopControls() {
    final flash = _cameraService.currentFlashMode;
    final flashLabel = flash == FlashMode.torch ? 'On' : (flash == FlashMode.auto ? 'Auto' : 'Off');
    final hasMultipleCameras = _cameraService.availableCameras.length > 1;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
          onPressed: _handleClose,
        ),

        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Switch Camera (Front/Rear or Secondary Webcam)
            if (hasMultipleCameras)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 22),
                  tooltip: 'Switch Camera Lens',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    _cameraService.switchCamera();
                  },
                ),
              ),

            // Torch / Flash Toggle
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                _cameraService.cycleFlashMode();
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      flash == FlashMode.off ? Icons.flash_off_rounded : Icons.flash_on_rounded,
                      color: flash == FlashMode.torch ? const Color(0xFFFBBF24) : Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(flashLabel, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Auto / Manual Capture Toggle
            InkWell(
              onTap: () => setState(() => _isAutoCapture = !_isAutoCapture),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isAutoCapture ? PeerLinkColors.primaryBlue : Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _isAutoCapture ? PeerLinkColors.primaryBlue : Colors.white24),
                ),
                child: Text(
                  _isAutoCapture ? 'Auto Capture' : 'Manual',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: DocScanPresetMode.values.map((preset) {
          final isSelected = _activePreset == preset;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(preset.displayName),
              selected: isSelected,
              onSelected: (sel) {
                if (sel) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _activePreset = preset;
                    _project.presetMode = preset;
                  });
                }
              },
              selectedColor: PeerLinkColors.primaryBlue,
              backgroundColor: Colors.black54,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              side: BorderSide(
                color: isSelected ? PeerLinkColors.primaryBlue : Colors.white24,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildShutterBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Gallery / File Import
          IconButton(
            icon: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 28),
            tooltip: 'Import Document from Files',
            onPressed: _importFromGallery,
          ),

          // Main Physical Shutter Button
          GestureDetector(
            onTap: _isCapturing ? null : _capturePage,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
                color: Colors.transparent,
              ),
              child: Center(
                child: _isCapturing
                    ? const CircularProgressIndicator(color: Colors.white, strokeWidth: 3)
                    : Container(
                        width: 58,
                        height: 58,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),

          // Review & Save Stack Counter
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 28),
                tooltip: 'Review & Save (${_project.pageCount})',
                onPressed: _project.pages.isNotEmpty ? _navigateToReader : null,
              ),
              if (_project.pages.isNotEmpty)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: PeerLinkColors.primaryBlue,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                    child: Center(
                      child: Text(
                        '${_project.pageCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _capturePage() async {
    if (_isCapturing) return;
    HapticFeedback.mediumImpact();
    setState(() => _isCapturing = true);

    try {
      // 1. Take genuine photo with camera service into session directory
      final imageFile = await _cameraService.takePicture(destinationDir: _session.directory);

      // 2. Add raw capture to project
      final page = _studio.addRawPage(
        rawImageFile: imageFile,
        filter: _activePreset == DocScanPresetMode.receipt
            ? DocScanFilterPreset.vibrantReceipt
            : DocScanFilterPreset.documentSharp,
      );

      setState(() => _isCapturing = false);

      // 3. Open Interactive Crop Screen for perspective tuning
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => DocumentCropView(
              page: page,
              onCropConfirmed: () => setState(() {}),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error capturing page: $e');
      setState(() => _isCapturing = false);
    }
  }

  Future<void> _importFromGallery() async {
    try {
      List<String> pickedPaths = [];

      if (PlatformCapabilities.isWindows) {
        pickedPaths = await WindowsFileDialog.pickFiles(
          title: 'Select Document Photo(s) or PDF',
        );
      } else if (PlatformCapabilities.isAndroid) {
        final uris = await AndroidNodeBridge.instance.pickContentUris();
        if (uris.isNotEmpty) pickedPaths = uris;
      }

      if (pickedPaths.isEmpty) return;

      for (final srcPath in pickedPaths) {
        final srcFile = File(srcPath);
        if (!srcFile.existsSync()) continue;

        // Copy into isolated session directory
        final name = srcFile.uri.pathSegments.last;
        final dest = File('${_session.path}${Platform.pathSeparator}$name');
        await srcFile.copy(dest.path);

        _studio.addRawPage(
          rawImageFile: dest,
          filter: DocScanFilterPreset.documentSharp,
        );
      }

      setState(() {});

      if (_project.pages.isNotEmpty && mounted) {
        _navigateToReader();
      }
    } catch (e) {
      debugPrint('Error importing file: $e');
    }
  }

  void _navigateToReader() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentReaderView(
          project: _project,
          sessionId: _session.id,
        ),
      ),
    ).then((_) => widget.onCompleted?.call());
  }
}
