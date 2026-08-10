import 'dart:async';
import 'package:flutter/services.dart';

/// Represents the state of a phone call as reported by Android TelephonyManager.
enum CallState {
  /// No active call. The phone is idle.
  idle,

  /// An incoming call is ringing (or waiting).
  ringing,

  /// A call is active (dialing, connected, or on hold).
  /// This is CALL_STATE_OFFHOOK — the state you want to detect for an active call.
  offhook,

  /// State could not be determined.
  unknown,
}

/// An event representing a call state transition and any associated metadata.
class CallStateEvent {
  const CallStateEvent({
    required this.state,
    this.callerNumber,
    this.callerName,
  });

  final CallState state;
  final String? callerNumber;
  final String? callerName;
}

/// Parses the string state name from the platform channel into a [CallState].
CallState _parseCallState(String state) {
  switch (state) {
    case 'IDLE':
      return CallState.idle;
    case 'RINGING':
      return CallState.ringing;
    case 'OFFHOOK':
      return CallState.offhook;
    default:
      return CallState.unknown;
  }
}

/// Service that communicates with the Android platform channel to detect
/// phone call state changes.
///
/// Uses [TelephonyManager.CallStateListener] on API 31+ and falls back to
/// the deprecated [PhoneStateListener] on older Android versions.
///
/// Usage:
/// ```dart
/// final callService = CallStateService();
///
/// // Request permission first
/// final granted = await callService.requestPhonePermission();
///
/// // Then listen for state changes
/// callService.onCallStateChanged.listen((state) {
///   if (state == CallState.offhook) {
///     print('Call is now active!');
///   }
/// });
/// ```
class CallStateService {
  static const _methodChannel =
      MethodChannel('com.example.recordd/call_state');
  static const _eventChannel =
      EventChannel('com.example.recordd/call_state_events');

  Stream<CallStateEvent>? _callStateStream;

  /// A broadcast stream of [CallStateEvent] changes.
  ///
  /// Each event represents a call state transition and may include caller metadata.
  Stream<CallStateEvent> get onCallStateChanged {
    _callStateStream ??= _eventChannel
        .receiveBroadcastStream()
        .map((event) {
          final map = Map<String, dynamic>.from(event as Map);
          final state = _parseCallState(map['state'] as String);
          return CallStateEvent(
            state: state,
            callerNumber: map['callerNumber'] as String?,
            callerName: map['callerName'] as String?,
          );
        });
    return _callStateStream!;
  }

  /// Returns the current call state from the platform.
  ///
  /// Throws a [PlatformException] if the READ_PHONE_STATE permission
  /// has not been granted.
  Future<CallState> getCurrentCallState() async {
    final String state =
        await _methodChannel.invokeMethod('getCurrentCallState');
    return _parseCallState(state);
  }

  /// Requests the READ_PHONE_STATE runtime permission.
  ///
  /// Returns `true` if the permission was granted, `false` otherwise.
  Future<bool> requestPhonePermission() async {
    final bool granted =
        await _methodChannel.invokeMethod('requestPhonePermission');
    return granted;
  }

  /// Checks whether the READ_PHONE_STATE permission is already granted.
  Future<bool> hasPhonePermission() async {
    final bool has =
        await _methodChannel.invokeMethod('hasPhonePermission');
    return has;
  }

  // ── Call Log / Contacts Permissions ─────────────────────────────────────

  Future<bool> requestCallLogPermission() async {
    final bool granted =
        await _methodChannel.invokeMethod('requestCallLogPermission');
    return granted;
  }

  Future<bool> hasCallLogPermission() async {
    final bool has =
        await _methodChannel.invokeMethod('hasCallLogPermission');
    return has;
  }

  Future<bool> requestContactsPermission() async {
    final bool granted =
        await _methodChannel.invokeMethod('requestContactsPermission');
    return granted;
  }

  Future<bool> hasContactsPermission() async {
    final bool has =
        await _methodChannel.invokeMethod('hasContactsPermission');
    return has;
  }

  // ── Speakerphone control ────────────────────────────────────────────────

  /// Enables or disables the speakerphone via [AudioManager.setSpeakerphoneOn].
  ///
  /// No special permissions are required — this is a standard AudioManager API.
  Future<void> setSpeakerphoneOn(bool enabled) async {
    await _methodChannel
        .invokeMethod('setSpeakerphoneOn', {'enabled': enabled});
  }

  /// Returns whether the speakerphone is currently enabled.
  Future<bool> isSpeakerphoneOn() async {
    final bool on =
        await _methodChannel.invokeMethod('isSpeakerphoneOn');
    return on;
  }

  // ── Audio recording (MediaRecorder) ─────────────────────────────────────

  /// Starts ambient capture using [MediaRecorder] with
  /// [AudioSource.VOICE_RECOGNITION].
  ///
  /// VOICE_RECOGNITION applies hardware echo cancellation on most OEMs,
  /// which produces cleaner recordings when the speakerphone is on.
  ///
  /// Returns the absolute path of the .m4a file being written.
  ///
  /// Throws a [PlatformException] if the RECORD_AUDIO permission is missing
  /// or if the MediaRecorder fails to start.
  Future<String> startRecording({String? fileName}) async {
    final String path =
        await _methodChannel.invokeMethod('startRecording', {
      if (fileName != null) 'fileName': fileName,
    });
    return path;
  }

  /// Stops the running MediaRecorder and finalises the file.
  ///
  /// Returns the absolute path of the finished recording, or `null` if
  /// nothing was recording.
  Future<String?> stopRecording() async {
    final String? path =
        await _methodChannel.invokeMethod<String?>('stopRecording');
    return path;
  }

  /// Returns `true` if the MediaRecorder is currently capturing audio.
  Future<bool> isRecording() async {
    final bool recording =
        await _methodChannel.invokeMethod('isRecording');
    return recording;
  }

  /// Deletes the recording file at the given [path].
  ///
  /// Returns `true` if the file was found and successfully deleted.
  Future<bool> deleteRecording(String path) async {
    final bool deleted =
        await _methodChannel.invokeMethod('deleteRecording', {'path': path});
    return deleted;
  }

  // ── Audio permission ────────────────────────────────────────────────────

  /// Requests the RECORD_AUDIO runtime permission.
  ///
  /// Returns `true` if the permission was granted, `false` otherwise.
  Future<bool> requestAudioPermission() async {
    final bool granted =
        await _methodChannel.invokeMethod('requestAudioPermission');
    return granted;
  }

  /// Checks whether the RECORD_AUDIO permission is already granted.
  Future<bool> hasAudioPermission() async {
    final bool has =
        await _methodChannel.invokeMethod('hasAudioPermission');
    return has;
  }

  // ── Notification permission ─────────────────────────────────────────────

  /// Requests the POST_NOTIFICATIONS permission (API 33+).
  ///
  /// On older Android versions this is a no-op that returns `true` because
  /// notifications do not require a runtime permission there.
  ///
  /// This permission is needed so the foreground service can display the
  /// persistent "Recording in progress" notification.
  Future<bool> requestNotificationPermission() async {
    final bool granted =
        await _methodChannel.invokeMethod('requestNotificationPermission');
    return granted;
  }
}
