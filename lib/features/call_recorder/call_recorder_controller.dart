import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../../services/call_state_service.dart';
import 'models/recording_metadata.dart';
import 'services/recording_repository.dart';

/// The overall UI state of the call recorder screen.
enum RecorderStatus {
  /// User has not yet pressed the record button.
  idle,

  /// User pressed record — the app is now armed and waiting for a call to connect.
  armed,

  /// A call became active (OFFHOOK) while armed; consent dialog is pending.
  awaitingConsent,

  /// User consented — recording is in progress.
  recording,

  /// Recording just finished — the save/discard dialog is pending.
  awaitingDisposition,

  /// Recording was saved or discarded — ready to arm again.
  stopped,
}

/// Lightweight controller that manages the recording state machine and
/// listens to [CallStateService] for call state transitions.
///
/// Callers must call [dispose] to cancel the subscription.
class CallRecorderController {
  CallRecorderController({required this.callStateService});

  final CallStateService callStateService;

  // ── Public state (observed by the UI via callbacks) ──────────────────────

  RecorderStatus _status = RecorderStatus.idle;
  RecorderStatus get status => _status;

  CallState _callState = CallState.idle;
  CallState get callState => _callState;

  /// The file path of the current or most recent recording.
  String? _recordingPath;
  String? get recordingPath => _recordingPath;

  String? _callerNumber;
  String? get callerNumber => _callerNumber;

  String? _callerName;
  String? get callerName => _callerName;

  /// Duration of the last finished recording (frozen at call-end).
  Duration lastRecordingDuration = Duration.zero;

  /// Whether the last recording was saved (true) or discarded (false).
  /// Null until the user decides.
  bool? _lastSaveDecision;
  bool? get lastSaveDecision => _lastSaveDecision;

  /// Called whenever status or callState changes so the widget can rebuild.
  VoidCallback? onStateChanged;

  /// Called when a call goes OFFHOOK while armed — the UI should show the
  /// consent dialog at this moment.
  VoidCallback? onConsentRequired;

  /// Called when a recording finishes (call ended or user stopped) — the UI
  /// should show the save/discard dialog.
  VoidCallback? onRecordingFinished;

  // ── Private ───────────────────────────────────────────────────────────────

  StreamSubscription<CallStateEvent>? _subscription;
  CallState _prevCallState = CallState.idle;

  /// Whether the speakerphone was already on before we toggled it.
  bool _speakerWasOn = false;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Start watching the call state stream.
  void startListening() {
    _subscription ??= callStateService.onCallStateChanged.listen(_onCallState);
  }

  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }

  // ── Public API ────────────────────────────────────────────────────────────

  /// User presses the record button → arm the recorder.
  void arm() {
    if (_status != RecorderStatus.idle && _status != RecorderStatus.stopped) {
      return;
    }
    _lastSaveDecision = null;
    _setStatus(RecorderStatus.armed);
    startListening();

    // If a call is already active (user armed after picking up), skip waiting
    // for the OFFHOOK transition and go straight to consent.
    _checkIfAlreadyInCall();
  }

  /// Check if the phone is already in a call when arming.
  /// This handles the case where the user starts a call first then presses record,
  /// or picks up an incoming call before arming.
  Future<void> _checkIfAlreadyInCall() async {
    try {
      final currentState = await callStateService.getCurrentCallState();
      if (currentState == CallState.offhook &&
          _status == RecorderStatus.armed) {
        _callState = CallState.offhook;
        _setStatus(RecorderStatus.awaitingConsent);
        onConsentRequired?.call();
      }
    } catch (_) {
      // Permission not granted or platform error — the event stream
      // will still catch the transition if it happens later.
    }
  }

  /// User presses the record button again while armed → disarm.
  void disarm() {
    if (_status != RecorderStatus.armed) return;
    _setStatus(RecorderStatus.idle);
  }

  /// User answered "Yes" in the consent dialog.
  ///
  /// Automatically enables the speakerphone so the device mic picks up
  /// both sides of the conversation, then starts the MediaRecorder.
  void consentGranted() {
    if (_status != RecorderStatus.awaitingConsent) return;
    _setStatus(RecorderStatus.recording);
    _startRecordingSequence();
  }

  /// Runs the speaker-on → delay → start-recorder sequence.
  Future<void> _startRecordingSequence() async {
    await _enableSpeakerphone();
    await _startMediaRecorder();
  }

  /// User answered "No" / dismissed the consent dialog.
  void consentDenied() {
    if (_status != RecorderStatus.awaitingConsent) return;
    // Go back to armed so we catch the next call.
    _setStatus(RecorderStatus.armed);
  }

  /// User manually stops a recording (from the button, not call-end).
  void stopRecording() {
    if (_status != RecorderStatus.recording) return;
    _finishRecording();
  }

  /// User chose "Save" in the save/discard dialog.
  void confirmSave() {
    if (_status != RecorderStatus.awaitingDisposition) return;
    _lastSaveDecision = true;

    if (_recordingPath != null) {
      final repo = RecordingRepository();
      repo.saveRecording(RecordingMetadata(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        filePath: _recordingPath!,
        timestamp: DateTime.now(),
        durationMs: lastRecordingDuration.inMilliseconds,
        callerNumber: _callerNumber,
        callerName: _callerName,
      ));
    }

    _setStatus(RecorderStatus.stopped);
  }

  /// User chose "Discard" in the save/discard dialog.
  void confirmDiscard() {
    if (_status != RecorderStatus.awaitingDisposition) return;
    _lastSaveDecision = false;
    _deleteRecordingFile();
    _setStatus(RecorderStatus.stopped);
  }

  // ── Internal ──────────────────────────────────────────────────────────────

  void _onCallState(CallStateEvent event) {
    _prevCallState = _callState;
    _callState = event.state;

    if (event.callerNumber != null) _callerNumber = event.callerNumber;
    if (event.callerName != null) _callerName = event.callerName;

    final state = event.state;

    // Detect RINGING/DIALING → OFFHOOK transition while armed.
    final wentOffhook = state == CallState.offhook &&
        (_prevCallState == CallState.ringing ||
            _prevCallState == CallState.idle ||
            _prevCallState == CallState.unknown);

    if (_status == RecorderStatus.armed && wentOffhook) {
      _setStatus(RecorderStatus.awaitingConsent);
      onConsentRequired?.call();
    }

    // Call ended — stop any active recording and prompt save/discard.
    if (state == CallState.idle && _status == RecorderStatus.recording) {
      _finishRecording();
    }

    onStateChanged?.call();
  }

  /// Shared path for ending a recording — whether by call-end or manual stop.
  void _finishRecording() {
    _stopMediaRecorder();
    _restoreSpeakerphone();
    _setStatus(RecorderStatus.awaitingDisposition);
    onRecordingFinished?.call();
  }

  void _setStatus(RecorderStatus next) {
    _status = next;
    onStateChanged?.call();
  }

  // ── Speakerphone helpers ──────────────────────────────────────────────────

  Future<void> _enableSpeakerphone() async {
    try {
      _speakerWasOn = await callStateService.isSpeakerphoneOn();
      debugPrint('Recordd: speakerWasOn=$_speakerWasOn, enabling...');
      if (!_speakerWasOn) {
        await callStateService.setSpeakerphoneOn(true);
        // Give the audio subsystem time to route audio through the speaker
        // before we start the MediaRecorder. Samsung devices need ~800ms.
        await Future.delayed(const Duration(milliseconds: 800));
      }
      final isOn = await callStateService.isSpeakerphoneOn();
      debugPrint('Recordd: speakerphone after enable: $isOn');
    } catch (e) {
      debugPrint('Recordd: _enableSpeakerphone FAILED: $e');
    }
  }

  Future<void> _restoreSpeakerphone() async {
    try {
      if (!_speakerWasOn) {
        await callStateService.setSpeakerphoneOn(false);
      }
    } catch (e) {
      debugPrint('Recordd: _restoreSpeakerphone FAILED: $e');
    }
  }

  // ── MediaRecorder helpers ─────────────────────────────────────────────────

  Future<void> _startMediaRecorder() async {
    try {
      final callerIdentifier = _callerName ?? _callerNumber ?? 'Unknown';
      
      // Determine the recording count for this caller
      final repo = RecordingRepository();
      final allRecordings = repo.getAllRecordings();
      final previousCount = allRecordings.where((r) => 
        (r.callerName ?? r.callerNumber ?? 'Unknown') == callerIdentifier
      ).length;
      final count = previousCount + 1;

      // Format date
      final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
      
      // Sanitize identifier for filename (remove invalid characters)
      final safeName = callerIdentifier.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final fileName = '${safeName}_${count}_$dateStr.m4a';

      debugPrint('Recordd: starting recording → $fileName');
      _recordingPath = await callStateService.startRecording(fileName: fileName);
      debugPrint('Recordd: recording started → $_recordingPath');
    } catch (e) {
      debugPrint('Recordd: _startMediaRecorder FAILED: $e');
      _recordingPath = null;
    }
  }

  Future<void> _stopMediaRecorder() async {
    try {
      final path = await callStateService.stopRecording();
      debugPrint('Recordd: recording stopped → $path');
      // Keep the last known path (from start) if stop returns null.
      if (path != null) _recordingPath = path;
    } catch (e) {
      debugPrint('Recordd: _stopMediaRecorder FAILED: $e');
    }
  }

  Future<void> _deleteRecordingFile() async {
    final path = _recordingPath;
    if (path == null) return;
    try {
      await callStateService.deleteRecording(path);
    } catch (_) {
      // Best-effort — file may already be gone.
    }
    _recordingPath = null;
  }
}

// Typedef so widgets can pass plain callbacks without importing dart:ui.
typedef VoidCallback = void Function();
