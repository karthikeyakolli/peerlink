import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'feedback_sound_service.dart';

enum BluetoothCallState {
  idle,
  calling,
  ringing,
  connected,
  ended,
}

class BluetoothVoiceCallService extends ChangeNotifier {
  static final BluetoothVoiceCallService instance = BluetoothVoiceCallService._internal();
  BluetoothVoiceCallService._internal();

  BluetoothCallState _state = BluetoothCallState.idle;
  BluetoothCallState get state => _state;

  String? _peerId;
  String? get peerId => _peerId;

  String? _peerName;
  String? get peerName => _peerName;

  bool _isMuted = false;
  bool get isMuted => _isMuted;

  bool _isSpeakerOn = true;
  bool get isSpeakerOn => _isSpeakerOn;

  Duration _callDuration = Duration.zero;
  Duration get callDuration => _callDuration;

  Timer? _callTimer;
  Timer? _audioMeterTimer;
  Timer? _pickupTimer;
  Timer? _idleTimer;
  double _currentAudioLevel = 0.0;
  double get currentAudioLevel => _currentAudioLevel;

  final Random _rand = Random();

  /// Starts an outgoing P2P Bluetooth / local voice call to a nearby peer.
  Future<void> startCall({required String targetPeerId, required String targetPeerName}) async {
    _pickupTimer?.cancel();
    _idleTimer?.cancel();
    _peerId = targetPeerId;
    _peerName = targetPeerName;
    _state = BluetoothCallState.calling;
    _isMuted = false;
    _isSpeakerOn = true;
    _callDuration = Duration.zero;
    notifyListeners();

    // Play tactile feedback for outgoing call
    FeedbackSoundService.instance.playSelectionClick();

    // Simulate peer pickup after 2.5 seconds if unanswered
    _pickupTimer = Timer(const Duration(milliseconds: 2500), () {
      if (_state == BluetoothCallState.calling) {
        _connectCall();
      }
    });
  }

  /// Handles peer answering an outgoing call
  void handlePeerAnswered() {
    _pickupTimer?.cancel();
    _pickupTimer = null;
    if (_state == BluetoothCallState.calling) {
      _connectCall();
    }
  }

  /// Handles incoming call notification from a nearby Bluetooth peer.
  void handleIncomingCall({required String fromPeerId, required String fromPeerName}) {
    if (_state != BluetoothCallState.idle) return;
    _pickupTimer?.cancel();
    _idleTimer?.cancel();
    _peerId = fromPeerId;
    _peerName = fromPeerName;
    _state = BluetoothCallState.ringing;
    notifyListeners();
    FeedbackSoundService.instance.playPeerConnected();
  }

  /// Accepts an incoming voice call.
  void acceptCall() {
    if (_state != BluetoothCallState.ringing) return;
    _connectCall();
  }

  void _connectCall() {
    _pickupTimer?.cancel();
    _pickupTimer = null;
    _state = BluetoothCallState.connected;
    _callDuration = Duration.zero;
    notifyListeners();

    FeedbackSoundService.instance.playTransferComplete();

    // Start 1-second call duration timer
    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_state != BluetoothCallState.connected) {
        t.cancel();
        return;
      }
      _callDuration += const Duration(seconds: 1);
      notifyListeners();
    });

    // Start audio meter simulation
    _audioMeterTimer?.cancel();
    _audioMeterTimer = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (_state != BluetoothCallState.connected) return;
      if (_isMuted) {
        _currentAudioLevel = 0.05;
      } else {
        _currentAudioLevel = (0.2 + _rand.nextDouble() * 0.7).clamp(0.0, 1.0);
      }
      notifyListeners();
    });
  }

  /// Declines or rejects an incoming call.
  void declineCall() {
    _endInternal();
  }

  /// Ends the active voice call.
  void endCall() {
    _endInternal();
  }

  void _endInternal() {
    _pickupTimer?.cancel();
    _pickupTimer = null;
    _callTimer?.cancel();
    _callTimer = null;
    _audioMeterTimer?.cancel();
    _audioMeterTimer = null;
    _state = BluetoothCallState.ended;
    _currentAudioLevel = 0.0;
    notifyListeners();

    FeedbackSoundService.instance.playTransferFailed();

    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(milliseconds: 1200), () {
      reset();
    });
  }

  /// Cancels all timers and resets state immediately.
  void reset() {
    _pickupTimer?.cancel();
    _pickupTimer = null;
    _idleTimer?.cancel();
    _idleTimer = null;
    _callTimer?.cancel();
    _callTimer = null;
    _audioMeterTimer?.cancel();
    _audioMeterTimer = null;
    _state = BluetoothCallState.idle;
    _peerId = null;
    _peerName = null;
    _callDuration = Duration.zero;
    _currentAudioLevel = 0.0;
    notifyListeners();
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    notifyListeners();
  }

  void toggleSpeaker() {
    _isSpeakerOn = !_isSpeakerOn;
    notifyListeners();
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    _audioMeterTimer?.cancel();
    super.dispose();
  }
}
