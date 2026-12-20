import 'dart:async';
import 'package:flutter/foundation.dart';
import '../platform/platform_capabilities.dart';
import 'bluetooth_service.dart';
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

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  bool _isMuted = false;
  bool get isMuted => _isMuted;

  bool _isSpeakerOn = true;
  bool get isSpeakerOn => _isSpeakerOn;

  Duration _callDuration = Duration.zero;
  Duration get callDuration => _callDuration;

  Timer? _callTimer;
  Timer? _idleTimer;
  StreamSubscription<Map<String, dynamic>>? _signalSub;
  StreamSubscription<double>? _audioLevelSub;
  double _currentAudioLevel = 0.0;
  double get currentAudioLevel => _currentAudioLevel;

  void _ensureListenersAttached() {
    _signalSub ??= BluetoothService.instance.callSignalStream.listen((evt) {
      final signal = evt['signal']?.toString();
      switch (signal) {
        case 'call_offer':
          handleIncomingCall(
            fromPeerId: evt['senderDeviceId']?.toString() ?? 'bt_peer',
            fromPeerName: evt['senderName']?.toString() ?? 'Bluetooth Peer',
          );
          break;
        case 'call_accept':
          handlePeerAnswered();
          break;
        case 'call_decline':
        case 'call_end':
          _endInternal(message: signal == 'call_decline' ? 'Call declined by peer' : 'Peer ended call');
          break;
      }
    });

    _audioLevelSub ??= BluetoothService.instance.audioLevelStream.listen((level) {
      if (_state == BluetoothCallState.connected) {
        _currentAudioLevel = _isMuted ? 0.0 : level;
        notifyListeners();
      }
    });
  }

  /// Starts an outgoing real-time P2P Bluetooth RFCOMM voice call.
  Future<void> startCall({required String targetPeerId, required String targetPeerName}) async {
    _ensureListenersAttached();
    _idleTimer?.cancel();
    _peerId = targetPeerId;
    _peerName = targetPeerName;
    _statusMessage = 'Connecting via Bluetooth RFCOMM...';
    _state = BluetoothCallState.calling;
    _isMuted = false;
    _isSpeakerOn = true;
    _callDuration = Duration.zero;
    notifyListeners();

    FeedbackSoundService.instance.playSelectionClick();

    if (!PlatformCapabilities.isAndroid) {
      _statusMessage = 'Bluetooth voice calling requires an Android device with Bluetooth & Microphone.';
      notifyListeners();
      return;
    }

    final bt = BluetoothService.instance;
    final connected = bt.isConnected && bt.connectedDeviceId == targetPeerId
        ? true
        : await bt.connectToPeer(targetPeerId);

    if (!connected) {
      _statusMessage = 'Could not connect to $targetPeerName. Ensure both phones have Bluetooth ON, are paired, and have PeerLink open.';
      notifyListeners();
      return;
    }

    final sent = await bt.sendControlPacket(type: 'call_offer');
    if (sent) {
      _statusMessage = 'Ringing $targetPeerName...';
    } else {
      _statusMessage = 'Failed to send call signal over Bluetooth.';
    }
    notifyListeners();
  }

  /// Handles peer answering an outgoing call.
  Future<void> handlePeerAnswered() async {
    if (_state == BluetoothCallState.calling) {
      await _connectCall();
    }
  }

  /// Handles incoming call notification from a nearby Bluetooth peer.
  void handleIncomingCall({required String fromPeerId, required String fromPeerName}) {
    _ensureListenersAttached();
    if (_state != BluetoothCallState.idle) return;
    _idleTimer?.cancel();
    _peerId = fromPeerId;
    _peerName = fromPeerName;
    _statusMessage = 'Incoming Bluetooth voice call...';
    _state = BluetoothCallState.ringing;
    notifyListeners();
    FeedbackSoundService.instance.playPeerConnected();
  }

  /// Accepts an incoming voice call and starts bidirectional PCM streaming.
  Future<void> acceptCall() async {
    if (_state != BluetoothCallState.ringing) return;
    if (PlatformCapabilities.isAndroid) {
      await BluetoothService.instance.sendControlPacket(type: 'call_accept');
    }
    await _connectCall();
  }

  Future<void> _connectCall() async {
    _state = BluetoothCallState.connected;
    _callDuration = Duration.zero;
    _statusMessage = 'Connected • Live PCM Audio';
    notifyListeners();

    FeedbackSoundService.instance.playTransferComplete();

    if (PlatformCapabilities.isAndroid) {
      final started = await BluetoothService.instance.startVoiceStream();
      if (!started) {
        _statusMessage = 'Connected, but microphone stream failed (grant Microphone permission).';
        notifyListeners();
      }
      await BluetoothService.instance.setVoiceSpeakerOn(_isSpeakerOn);
      await BluetoothService.instance.setVoiceMuted(_isMuted);
    }

    _callTimer?.cancel();
    _callTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_state != BluetoothCallState.connected) {
        t.cancel();
        return;
      }
      _callDuration += const Duration(seconds: 1);
      notifyListeners();
    });
  }

  /// Declines or rejects an incoming call.
  Future<void> declineCall() async {
    if (PlatformCapabilities.isAndroid) {
      await BluetoothService.instance.sendControlPacket(type: 'call_decline');
    }
    _endInternal(message: 'Call declined');
  }

  /// Ends the active voice call.
  Future<void> endCall() async {
    if (PlatformCapabilities.isAndroid) {
      await BluetoothService.instance.sendControlPacket(type: 'call_end');
    }
    _endInternal(message: 'Call ended');
  }

  void _endInternal({String? message}) {
    _callTimer?.cancel();
    _callTimer = null;
    BluetoothService.instance.stopVoiceStream();
    _state = BluetoothCallState.ended;
    _statusMessage = message ?? 'Call ended';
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
    _idleTimer?.cancel();
    _idleTimer = null;
    _callTimer?.cancel();
    _callTimer = null;
    BluetoothService.instance.stopVoiceStream();
    _state = BluetoothCallState.idle;
    _peerId = null;
    _peerName = null;
    _statusMessage = null;
    _callDuration = Duration.zero;
    _currentAudioLevel = 0.0;
    notifyListeners();
  }

  void toggleMute() {
    _isMuted = !_isMuted;
    if (_isMuted) _currentAudioLevel = 0.0;
    BluetoothService.instance.setVoiceMuted(_isMuted);
    notifyListeners();
  }

  void toggleSpeaker() {
    _isSpeakerOn = !_isSpeakerOn;
    BluetoothService.instance.setVoiceSpeakerOn(_isSpeakerOn);
    notifyListeners();
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    _signalSub?.cancel();
    _audioLevelSub?.cancel();
    super.dispose();
  }
}
