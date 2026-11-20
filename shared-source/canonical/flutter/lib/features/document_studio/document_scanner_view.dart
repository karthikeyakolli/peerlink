import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../core/file_converter_service.dart';
import '../../design_system/colors/peerlink_colors.dart';
import 'document_crop_view.dart';
import 'document_reader_view.dart';

/// Full-Screen Document Scanner with Preset Modes (Document, ID Card 2-in-1, Book, Receipt),
/// Torch controls, Shutter with page counter, and seamless transition to perspective crop & reader.
class DocumentScannerView extends StatefulWidget {
  final VoidCallback? onCompleted;

  const DocumentScannerView({super.key, this.onCompleted});

  @override
  State<DocumentScannerView> createState() => _DocumentScannerViewState();
}

class _DocumentScannerViewState extends State<DocumentScannerView> {
  final DocumentStudioService _studio = DocumentStudioService.instance;
  late DocumentProject _project;

  DocScanPresetMode _activePreset = DocScanPresetMode.document;
  String _torchMode = 'Auto'; // Auto, On, Off
  bool _isAutoCapture = false;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _project = _studio.createNewProject(
      title: 'Scanned Document',
      presetMode: _activePreset,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Viewfinder Area with Alignment Frame
            _buildViewfinder(),

            // Top Control Bar
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: _buildTopControls(),
            ),

            // Bottom Control Area (Presets + Shutter)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Preset Mode Strip
                  _buildPresetSelector(),
                  const SizedBox(height: 16),

                  // Shutter and Actions
                  _buildShutterBar(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewfinder() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth * 0.85;
        final h = _activePreset == DocScanPresetMode.idCardFrontBack
            ? w * 0.63 // ID card aspect ratio ~1.58
            : constraints.maxHeight * 0.60;

        return Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PeerLinkColors.verifiedGreen, width: 2),
                  color: Colors.white.withValues(alpha: 0.05),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.document_scanner_rounded, size: 48, color: Colors.white54),
                    const SizedBox(height: 12),
                    Text(
                      _activePreset.guidanceText,
                      style: const TextStyle(fontSize: 12, color: Colors.white70, fontWeight: FontWeight.w500),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),

              // Corner accents
              ..._buildCornerAccents(w, h),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildCornerAccents(double w, double h) {
    return [
      Positioned(
        top: 0,
        left: 0,
        child: Container(width: 24, height: 24, decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white, width: 3), left: BorderSide(color: Colors.white, width: 3)))),
      ),
      Positioned(
        top: 0,
        right: 0,
        child: Container(width: 24, height: 24, decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white, width: 3), right: BorderSide(color: Colors.white, width: 3)))),
      ),
      Positioned(
        bottom: 0,
        left: 0,
        child: Container(width: 24, height: 24, decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white, width: 3), left: BorderSide(color: Colors.white, width: 3)))),
      ),
      Positioned(
        bottom: 0,
        right: 0,
        child: Container(width: 24, height: 24, decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white, width: 3), right: BorderSide(color: Colors.white, width: 3)))),
      ),
    ];
  }

  Widget _buildTopControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),

        // Torch Mode Toggle
        InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              if (_torchMode == 'Auto') {
                _torchMode = 'On';
              } else if (_torchMode == 'On') {
                _torchMode = 'Off';
              } else {
                _torchMode = 'Auto';
              }
            });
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
                  _torchMode == 'Off' ? Icons.flash_off_rounded : Icons.flash_on_rounded,
                  color: _torchMode == 'On' ? const Color(0xFFFBBF24) : Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(_torchMode, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),

        // Auto/Manual Shutter toggle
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
          // Gallery Image Import
          IconButton(
            icon: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 28),
            tooltip: 'Import from Gallery',
            onPressed: _importFromGallery,
          ),

          // Main Shutter Button
          GestureDetector(
            onTap: _capturePage,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
                color: Colors.transparent,
              ),
              child: Center(
                child: Container(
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
                tooltip: 'Review & Save',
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
    HapticFeedback.mediumImpact();
    final tempDir = Directory.systemTemp;
    final idx = _project.pages.length + 1;
    final file = File('${tempDir.path}/scan_capture_$idx.bmp');

    final bmpBytes = FileConverterService.instance.createSolidBmp(
      width: 120,
      height: 160,
      red: 245,
      green: 245,
      blue: 245,
    );
    await file.writeAsBytes(bmpBytes);

    final page = _studio.addRawPage(
      rawImageFile: file,
      filter: DocScanFilterPreset.documentSharp,
    );

    setState(() {});

    // Open Interactive Crop Screen for immediate boundary fine-tuning
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => DocumentCropView(
            page: page,
            onCropConfirmed: () => setState(() {}),
          ),
        ),
      );
    }
  }

  Future<void> _importFromGallery() async {
    await _capturePage();
  }

  void _navigateToReader() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentReaderView(project: _project),
      ),
    );
  }
}
