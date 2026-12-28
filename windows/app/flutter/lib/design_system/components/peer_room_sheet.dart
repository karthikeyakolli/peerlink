import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/bluetooth_service.dart';
import '../../core/media/playback_backend.dart';
import '../../core/peer_room_service.dart';
import '../../core/received_files_service.dart';
import '../../features/media/video_theater_player.dart';
import '../../platform/windows_file_dialog.dart';
import '../colors/peerlink_colors.dart';

/// Full-Featured Stitch Design PeerRoom Multi-Peer Broadcast & Workspace Sheet.
/// Enables 1-to-many group drops, live room chat/links, and decentralized team rooms.
class PeerRoomSheet extends StatefulWidget {
  final String? hostDeviceId;

  const PeerRoomSheet({super.key, this.hostDeviceId});

  static Future<void> show(BuildContext context, {String? hostDeviceId}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PeerRoomSheet(hostDeviceId: hostDeviceId),
    );
  }

  @override
  State<PeerRoomSheet> createState() => _PeerRoomSheetState();
}

class _PeerRoomSheetState extends State<PeerRoomSheet> {
  // Stitch Design Tokens
  static const Color colorPrimary = Color(0xFF003FA3);
  static const Color colorSurface = Color(0xFFFAF8FF);
  static const Color colorSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color colorSurfaceContainerLow = Color(0xFFF3F3FE);
  static const Color colorOnSurface = Color(0xFF191B23);
  static const Color colorOnSurfaceVariant = Color(0xFF424654);
  static const Color colorOutlineVariant = Color(0xFFC3C6D7);

  final PeerRoomService _roomService = PeerRoomService.instance;
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _hostIpController = TextEditingController();
  final TextEditingController _roomNameController = TextEditingController(text: 'Team Collaboration Room');
  final TextEditingController _chatController = TextEditingController();

  PeerRoomSession? _currentSession;
  bool _isCreating = false;
  String? _statusMessage;
  String? _localHostHint;
  int _selectedTab = 0; // 0: Members & Files, 1: Live Chat & Notes, 2: Watch (LAN Video)

  @override
  void initState() {
    super.initState();
    _roomService.addListener(_onRoomServiceChanged);
  }

  @override
  void dispose() {
    _roomService.removeListener(_onRoomServiceChanged);
    _pinController.dispose();
    _hostIpController.dispose();
    _roomNameController.dispose();
    _chatController.dispose();
    super.dispose();
  }

  void _onRoomServiceChanged() {
    if (mounted && _currentSession != null) {
      final updated = _roomService.getRoom(_currentSession!.pin);
      setState(() {
        _currentSession = updated;
      });
    }
  }

  Future<void> _handleCreateRoom() async {
    final name = _roomNameController.text.trim();
    if (name.isEmpty) return;
    HapticFeedback.mediumImpact();
    final session = _roomService.createRoom(
      roomName: name,
      hostDeviceId: widget.hostDeviceId ?? 'local-host',
    );
    final hints = await _roomService.getLocalJoinHints();
    if (!mounted) return;
    setState(() {
      _currentSession = session;
      _localHostHint = hints.isNotEmpty ? hints.first : null;
      _statusMessage = _localHostHint != null
          ? 'Room live! PIN ${session.pin} • Host IP: $_localHostHint'
          : 'Room live! Share the 4-digit PIN with nearby peers.';
      _isCreating = false;
    });
  }

  Future<void> _handleJoinRoom() async {
    final pin = _pinController.text.trim();
    if (pin.length != 4) {
      setState(() => _statusMessage = 'Please enter a valid 4-digit PIN.');
      return;
    }
    final hostHint = _hostIpController.text.trim();
    HapticFeedback.mediumImpact();
    setState(() => _statusMessage = hostHint.isNotEmpty
        ? 'Connecting directly to $hostHint for room $pin…'
        : 'Searching local Wi-Fi for room $pin…');
    final realName = await BluetoothService.instance.getLocalDeviceName();
    final session = await _roomService.joinRoomRemote(
      pin: pin,
      deviceId: 'device-${DateTime.now().millisecondsSinceEpoch % 10000}',
      deviceName: (realName != null && realName.trim().isNotEmpty)
          ? realName.trim()
          : 'My Device (${Platform.operatingSystem})',
      hostHintIp: hostHint.isNotEmpty ? hostHint : null,
    );
    if (!mounted) return;
    if (session != null) {
      setState(() {
        _currentSession = session;
        _statusMessage = 'Connected to ${session.roomName}!';
      });
    } else {
      setState(() => _statusMessage = 'Room not found on this Wi-Fi. Keep host room open or enter Host IP above.');
    }
  }

  void _handleSendChatMessage() {
    final text = _chatController.text.trim();
    if (text.isEmpty || _currentSession == null) return;
    _roomService.sendRoomMessage(
      pin: _currentSession!.pin,
      senderId: widget.hostDeviceId ?? 'local-peer',
      senderName: 'You (${Platform.operatingSystem})',
      text: text,
      isHost: _currentSession!.hostDeviceId == (widget.hostDeviceId ?? 'local-host'),
    );
    _chatController.clear();
    setState(() {});
  }

  Future<void> _handleBroadcastFilePrompt() async {
    if (_currentSession == null) return;
    final recent = await ReceivedFilesService.instance.getReceivedFiles();
    if (!mounted) return;

    final chosen = await showDialog<ReceivedFileItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.wifi_channel_rounded, color: colorPrimary, size: 24),
            SizedBox(width: 8),
            Text(
              'Broadcast to Room',
              style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: recent.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No recent files in Vault. Add files to PeerLink first to broadcast.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: colorOnSurfaceVariant),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: recent.take(8).length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, idx) {
                    final f = recent[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colorSurfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.insert_drive_file_rounded, size: 20, color: colorPrimary),
                      ),
                      title: Text(f.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: 1),
                      subtitle: Text('${(f.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB', style: const TextStyle(fontSize: 11)),
                      onTap: () => Navigator.pop(ctx, f),
                    );
                  },
                ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              if (Platform.isWindows) {
                final picked = await WindowsFileDialog.pickFiles(title: 'Select File to Broadcast');
                if (picked.isNotEmpty && mounted && _currentSession != null) {
                  final f = File(picked.first);
                  final item = ReceivedFileItem(
                    name: f.uri.pathSegments.last,
                    path: f.path,
                    sizeBytes: f.lengthSync(),
                    lastModified: f.lastModifiedSync(),
                    category: ReceivedFilesService.instance.classifyExtension(f.path.split('.').last),
                    extension: f.path.split('.').last,
                  );
                  _broadcastChosenFile(item);
                }
              }
            },
            icon: const Icon(Icons.folder_open_rounded, size: 14),
            label: const Text('Browse Device...', style: TextStyle(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

    if (chosen != null && _currentSession != null) {
      _broadcastChosenFile(chosen);
    }
  }

  void _broadcastChosenFile(ReceivedFileItem chosen) {
    if (_currentSession == null) return;
    _roomService.broadcastFileToRoom(
      pin: _currentSession!.pin,
      senderName: 'You',
      fileName: chosen.name,
      fileSizeBytes: chosen.sizeBytes,
      filePath: chosen.path,
    );
    _roomService.sendRoomMessage(
      pin: _currentSession!.pin,
      senderId: 'local-user',
      senderName: 'You',
      text: '📎 Broadcasted file: ${chosen.name} (${(chosen.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB)',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Broadcasting "${chosen.name}" to all ${_currentSession!.members.length} room members...'),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorOutlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colorPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.groups_rounded, size: 24, color: colorPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _currentSession != null ? _currentSession!.roomName : 'PeerRoom Hub',
                              style: const TextStyle(
                                fontFamily: 'WixMadeforDisplay',
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: colorOnSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_currentSession != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              child: const Text(
                                'LIVE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        _currentSession != null
                            ? 'PIN: ${_currentSession!.pin} • ${_currentSession!.members.length} members connected'
                            : '1-to-many classroom & team broadcast drop',
                        style: const TextStyle(
                          fontFamily: 'InstrumentSans',
                          fontSize: 12,
                          color: colorOnSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 22, color: colorOnSurfaceVariant),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_statusMessage != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Text(
                  _statusMessage!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Content Area
            if (_currentSession == null) ...[
              _buildSetupView(),
            ] else ...[
              _buildActiveRoomView(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSetupView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_isCreating) ...[
          // Option 1: Host Room
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Host a Multi-Peer Room',
                  style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Generate a 4-digit PIN for nearby teammates to connect and receive broadcast files instantly.',
                  style: TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  key: const Key('peerroom_create_button'),
                  onPressed: () => setState(() => _isCreating = true),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: const Text('Host New PeerRoom', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorPrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Option 2: Join Existing Room
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Join an Existing Room',
                  style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Enter the 4-digit PIN shared by the room host.',
                  style: TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('peerroom_pin_input'),
                        controller: _pinController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 8, color: colorPrimary),
                        decoration: InputDecoration(
                          hintText: 'PIN',
                          hintStyle: const TextStyle(letterSpacing: 2, fontSize: 14, color: Colors.black26),
                          counterText: '',
                          isDense: true,
                          filled: true,
                          fillColor: colorSurfaceContainerLow,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: colorOutlineVariant),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const Key('peerroom_join_button'),
                      onPressed: _handleJoinRoom,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Join Room', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('peerroom_host_ip_input'),
                  controller: _hostIpController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'Host IP (optional fallback)',
                    hintText: 'e.g. 192.168.1.4:45821',
                    isDense: true,
                    filled: true,
                    fillColor: colorSurfaceContainerLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: colorOutlineVariant),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          // Creating custom room view
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set Room Details',
                  style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _roomNameController,
                  decoration: InputDecoration(
                    labelText: 'Room Name',
                    hintText: 'e.g. Design Sync, Classroom A',
                    filled: true,
                    fillColor: colorSurfaceContainerLow,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _isCreating = false),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _handleCreateRoom,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorPrimary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('Start & Generate PIN', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActiveRoomView() {
    final session = _currentSession!;

    return Expanded(
      child: Column(
        children: [
          // PIN Banner Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ROOM PIN (TAP TO COPY)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: colorOnSurfaceVariant)),
                      const SizedBox(height: 2),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: session.pin));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied PIN ${session.pin} to clipboard!'), duration: const Duration(seconds: 1)),
                          );
                        },
                        child: Row(
                          children: [
                            Text(
                              session.pin,
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 6, color: colorPrimary),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.copy_rounded, size: 16, color: colorPrimary),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _handleBroadcastFilePrompt,
                  icon: const Icon(Icons.upload_file_rounded, size: 16),
                  label: const Text('Broadcast File', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Tabs
          Container(
            decoration: BoxDecoration(
              color: colorSurfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedTab = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedTab == 0 ? colorSurfaceContainerLowest : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: _selectedTab == 0 ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4)] : null,
                      ),
                      child: Center(
                        child: Text(
                          'Share (${session.members.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedTab == 0 ? colorPrimary : colorOnSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedTab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedTab == 1 ? colorSurfaceContainerLowest : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: _selectedTab == 1 ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4)] : null,
                      ),
                      child: Center(
                        child: Text(
                          'Chat (${session.messages.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedTab == 1 ? colorPrimary : colorOnSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    key: const Key('peerroom_watch_tab'),
                    onTap: () => setState(() => _selectedTab = 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _selectedTab == 2 ? colorSurfaceContainerLowest : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: _selectedTab == 2 ? [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4)] : null,
                      ),
                      child: Center(
                        child: Text(
                          session.activeStream != null ? 'Watch ●' : 'Watch',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedTab == 2
                                ? colorPrimary
                                : (session.activeStream != null ? const Color(0xFF059669) : colorOnSurfaceVariant),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Tab View Body
          Expanded(
            child: _selectedTab == 0
                ? _buildMembersAndFilesTab(session)
                : (_selectedTab == 1 ? _buildChatTab(session) : _buildWatchTab(session)),
          ),

          const SizedBox(height: 10),
          // Leave / Close Room
          OutlinedButton.icon(
            onPressed: () {
              _roomService.closeRoom(session.pin);
              setState(() {
                _currentSession = null;
                _statusMessage = null;
                _isCreating = false;
              });
            },
            icon: const Icon(Icons.exit_to_app_rounded, size: 16),
            label: const Text('Leave / Close Room', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            style: OutlinedButton.styleFrom(
              foregroundColor: PeerLinkColors.dangerRed,
              side: const BorderSide(color: Color(0xFFFECACA)),
              minimumSize: const Size.fromHeight(38),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersAndFilesTab(PeerRoomSession session) {
    return ListView(
      children: [
        // Shared Files in Room
        if (session.sharedFiles.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'SHARED FILES IN ROOM',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: colorOnSurfaceVariant),
            ),
          ),
          ...session.sharedFiles.map((file) {
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorSurfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colorOutlineVariant),
              ),
              child: Row(
                children: [
                  const Icon(Icons.insert_drive_file_rounded, color: colorPrimary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(file.fileName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1),
                        Text(
                          '${(file.fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB • Shared by ${file.senderName}',
                          style: const TextStyle(fontSize: 11, color: colorOnSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.download_rounded, color: colorPrimary, size: 20),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Downloading ${file.fileName}...')),
                      );
                    },
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
        ],

        // Members List
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'CONNECTED MEMBERS',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: colorOnSurfaceVariant),
          ),
        ),
        if (session.members.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: const Center(
              child: Text(
                'Waiting for peers to join via PIN...',
                style: TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
              ),
            ),
          )
        else
          ...session.members.map((member) {
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colorSurfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colorOutlineVariant),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: colorPrimary.withValues(alpha: 0.12),
                    child: const Icon(Icons.devices_rounded, size: 16, color: colorPrimary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      member.deviceName,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text('Active', style: TextStyle(fontSize: 11, color: Color(0xFF10B981), fontWeight: FontWeight.w700)),
                ],
              ),
            );
          }),
      ],
    );
  }

  Future<void> _handleShareVideoStream() async {
    final session = _currentSession;
    if (session == null) return;
    final picked = await WindowsFileDialog.pickFiles(title: 'Select Video to Stream on LAN');
    if (picked.isEmpty) return;
    final path = picked.first;
    final realName = await BluetoothService.instance.getLocalDeviceName();
    final stream = await _roomService.shareVideoStream(
      pin: session.pin,
      filePath: path,
      hostName: (realName != null && realName.trim().isNotEmpty)
          ? realName.trim()
          : 'Host (${Platform.operatingSystem})',
    );
    if (!mounted) return;
    if (stream != null) {
      setState(() {
        _selectedTab = 2;
        _statusMessage = 'Streaming "${stream.fileName}" live on LAN!';
      });
    } else {
      setState(() => _statusMessage = 'Could not start video stream. Make sure the file exists.');
    }
  }

  Future<void> _handleShareSubtitle() async {
    final session = _currentSession;
    if (session == null) return;
    final picked = await WindowsFileDialog.pickFiles(title: 'Select Subtitle (.srt or .vtt)');
    if (picked.isEmpty) return;
    final ok = await _roomService.shareSubtitle(pin: session.pin, filePath: picked.first);
    if (!mounted) return;
    setState(() {
      _statusMessage = ok
          ? 'Subtitles attached to Watch Room!'
          : 'Could not attach subtitle file.';
    });
  }

  void _showWatchQrDialog(String watchUrl, String fileName) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Scan to Watch on LAN',
          style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 16, fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: watchUrl,
              version: QrVersions.auto,
              size: 210,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 10),
            Text(
              fileName,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              watchUrl,
              style: const TextStyle(fontSize: 10.5, color: colorOnSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: watchUrl));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Copied LAN watch URL!')),
              );
            },
            child: const Text('Copy URL'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchTab(PeerRoomSession session) {
    final stream = session.activeStream;
    final isHost = session.hostDeviceId == (widget.hostDeviceId ?? 'local-host');
    final watchUrl = _roomService.getWatchPageUrl(session.pin, hostHint: _localHostHint);
    final playUrl = _roomService.getStreamPlaybackUrl(session.pin, hostHint: _localHostHint);
    final localPath = _roomService.getLocalStreamPath(session.pin);

    if (stream == null) {
      return ListView(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorSurfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorOutlineVariant),
            ),
            child: Column(
              children: [
                const Icon(Icons.live_tv_rounded, size: 40, color: colorPrimary),
                const SizedBox(height: 10),
                const Text(
                  'LAN Watch Room',
                  style: TextStyle(fontFamily: 'WixMadeforDisplay', fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Stream a video directly over Wi-Fi so everyone in this room can watch instantly — no download needed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('peerroom_share_video_button'),
                  onPressed: _handleShareVideoStream,
                  icon: const Icon(Icons.video_library_rounded, size: 18),
                  label: const Text('Share Video on LAN', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(
                    backgroundColor: colorPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final sizeMb = (stream.fileSizeBytes / (1024 * 1024)).toStringAsFixed(1);
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorSurfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorOutlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wifi_tethering_rounded, size: 13, color: Color(0xFF047857)),
                        SizedBox(width: 4),
                        Text(
                          'LIVE',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF047857)),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text('$sizeMb MB', style: const TextStyle(fontSize: 11, color: colorOnSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                stream.fileName,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colorOnSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                'Hosted by ${stream.hostName} • Seekable HTTP Range stream',
                style: const TextStyle(fontSize: 11.5, color: colorOnSurfaceVariant),
              ),
              if (watchUrl != null) ...[
                const SizedBox(height: 10),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: watchUrl));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Copied LAN watch URL to clipboard!')),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: colorSurfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.public_rounded, size: 15, color: colorPrimary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            watchUrl,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colorPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.copy_rounded, size: 14, color: colorPrimary),
                      ],
                    ),
                  ),
                ),
              ],
              if (stream.subtitleName != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Subtitles: ${stream.subtitleName}',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('peerroom_play_stream_button'),
                      onPressed: () {
                        final source = (localPath != null && File(localPath).existsSync())
                            ? MediaSourceDescriptor.fromFilePath(localPath, title: stream.fileName)
                            : MediaSourceDescriptor.fromNetworkUrl(playUrl!, title: stream.fileName);
                        VideoTheaterPlayer.open(
                          context,
                          source: source,
                          watchRoomPin: session.pin,
                          isWatchRoomHost: isHost,
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: const Text('Play in App', style: TextStyle(fontWeight: FontWeight.w700)),
                      style: FilledButton.styleFrom(
                        backgroundColor: colorPrimary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  if (watchUrl != null) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: const Key('peerroom_watch_qr_button'),
                      tooltip: 'Show QR Code',
                      onPressed: () => _showWatchQrDialog(watchUrl, stream.fileName),
                      icon: const Icon(Icons.qr_code_2_rounded, color: colorPrimary),
                    ),
                  ],
                  if (isHost) ...[
                    const SizedBox(width: 4),
                    IconButton.outlined(
                      key: const Key('peerroom_subtitle_button'),
                      tooltip: 'Attach Subtitles (.srt)',
                      onPressed: _handleShareSubtitle,
                      icon: const Icon(Icons.subtitles_rounded, color: Color(0xFF0F766E)),
                    ),
                    const SizedBox(width: 4),
                    IconButton.outlined(
                      key: const Key('peerroom_stop_stream_button'),
                      tooltip: 'Stop Stream',
                      onPressed: () => _roomService.stopVideoStream(pin: session.pin),
                      icon: const Icon(Icons.stop_rounded, color: PeerLinkColors.dangerRed),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildChatTab(PeerRoomSession session) {
    return Column(
      children: [
        Expanded(
          child: session.messages.isEmpty
              ? const Center(
                  child: Text(
                    'No room notes or messages yet.\nShare links, meeting notes or credentials below.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  itemCount: session.messages.length,
                  itemBuilder: (ctx, idx) {
                    final msg = session.messages[idx];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: colorSurfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colorOutlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(msg.senderName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: colorPrimary)),
                              const Spacer(),
                              Text('${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 10, color: colorOnSurfaceVariant)),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(msg.text, style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _chatController,
                decoration: InputDecoration(
                  hintText: 'Type meeting note, link or message...',
                  hintStyle: const TextStyle(fontSize: 12),
                  filled: true,
                  fillColor: colorSurfaceContainerLowest,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: colorOutlineVariant),
                  ),
                ),
                onSubmitted: (_) => _handleSendChatMessage(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.send_rounded, color: colorPrimary),
              onPressed: _handleSendChatMessage,
            ),
          ],
        ),
      ],
    );
  }
}
