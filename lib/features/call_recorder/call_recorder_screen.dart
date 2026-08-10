import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/call_state_service.dart';
import 'call_recorder_controller.dart';
import 'widgets/consent_dialog.dart';
import 'widgets/record_button.dart';
import 'widgets/save_discard_dialog.dart';
import '../recordings/recordings_screen.dart';

/// The single screen for the call-recorder feature.
///
/// Responsibilities:
///  - Requests READ_PHONE_STATE permission on first launch.
///  - Shows a [RecordButton] the user arms to enable auto-recording.
///  - When a call goes OFFHOOK, shows the [showConsentDialog].
///  - Reflects the current [RecorderStatus] with animated labels/colours.
class CallRecorderScreen extends StatefulWidget {
  const CallRecorderScreen({super.key});

  @override
  State<CallRecorderScreen> createState() => _CallRecorderScreenState();
}

class _CallRecorderScreenState extends State<CallRecorderScreen>
    with TickerProviderStateMixin {
  final _callStateService = CallStateService();
  late final CallRecorderController _controller;

  // Status label animation
  late final AnimationController _labelCtrl;
  late final Animation<double> _labelOpacity;

  bool _permissionGranted = false;
  bool _consentDialogOpen = false;

  // Duration ticker for recording
  Duration _recordingDuration = Duration.zero;
  late final AnimationController _timerCtrl;

  @override
  void initState() {
    super.initState();

    _labelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: 1.0,
    );
    _labelOpacity = CurvedAnimation(parent: _labelCtrl, curve: Curves.easeIn);

    _timerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(days: 1), // effectively unbounded
    );

    _controller = CallRecorderController(callStateService: _callStateService)
      ..onStateChanged = _onControllerStateChanged
      ..onConsentRequired = _onConsentRequired
      ..onRecordingFinished = _onRecordingFinished;

    _checkPermission();
  }

  // ── Permission ────────────────────────────────────────────────────────────

  Future<void> _checkPermission() async {
    try {
      final hasPhone = await _callStateService.hasPhonePermission();
      final hasAudio = await _callStateService.hasAudioPermission();
      if (mounted) setState(() => _permissionGranted = hasPhone && hasAudio);
    } on PlatformException {
      // Not on Android — treat as granted for simulator/desktop usage.
      if (mounted) setState(() => _permissionGranted = true);
    }
  }

  Future<void> _requestPermission() async {
    try {
      // 1. Phone state (required for detecting calls)
      final phoneGranted = await _callStateService.requestPhonePermission();
      if (!phoneGranted) {
        if (mounted) setState(() => _permissionGranted = false);
        return;
      }
      
      // 2. Audio (required for recording)
      final audioGranted = await _callStateService.requestAudioPermission();
      if (!audioGranted) {
        if (mounted) setState(() => _permissionGranted = false);
        return;
      }

      // 3. Notification permission (API 33+) — needed for foreground service
      await _callStateService.requestNotificationPermission();

      // 4. Call Log (required to read incoming number)
      await _callStateService.requestCallLogPermission();

      // 5. Contacts (required to resolve incoming number to name)
      await _callStateService.requestContactsPermission();

      // Even if the user denies the latter permissions, core recording still works.
      if (mounted) setState(() => _permissionGranted = true);
    } on PlatformException {
      if (mounted) setState(() => _permissionGranted = false);
    }
  }

  // ── Controller callbacks ──────────────────────────────────────────────────

  void _onControllerStateChanged() {
    if (!mounted) return;
    _animateLabelTransition();

    final status = _controller.status;

    // Start/stop the recording timer.
    if (status == RecorderStatus.recording && !_timerCtrl.isAnimating) {
      _recordingDuration = Duration.zero;
      _timerCtrl.repeat(period: const Duration(seconds: 1));
      _timerCtrl.addListener(_tickTimer);
    } else if (status != RecorderStatus.recording) {
      _timerCtrl.stop();
      _timerCtrl.removeListener(_tickTimer);
    }

    setState(() {});
  }

  void _tickTimer() {
    if (_controller.status == RecorderStatus.recording && mounted) {
      setState(() => _recordingDuration += const Duration(seconds: 1));
    }
  }

  /// Called on a background isolate callback — must dispatch to the UI thread
  /// by using a post-frame callback, because [showConsentDialog] needs context.
  void _onConsentRequired() {
    if (_consentDialogOpen || !mounted) return;
    _consentDialogOpen = true;
    // Defer until after the current frame so the widget tree is stable.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final consented = await showConsentDialog(context);
      _consentDialogOpen = false;
      if (consented) {
        _controller.consentGranted();
      } else {
        _controller.consentDenied();
      }
    });
  }

  void _onRecordingFinished() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      
      final durationStr = _formatDuration(_recordingDuration);
      final path = _controller.recordingPath;
      final filename = path?.split('/').last;

      final disposition = await showSaveDiscardDialog(
        context,
        duration: durationStr,
        filename: filename,
      );
      
      if (!mounted) return;
      if (disposition == RecordingDisposition.save) {
        _controller.confirmSave();
      } else {
        _controller.confirmDiscard();
      }
    });
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _animateLabelTransition() {
    _labelCtrl.reverse().then((_) {
      if (mounted) _labelCtrl.forward();
    });
  }

  void _onRecordButtonPressed() {
    HapticFeedback.mediumImpact();
    switch (_controller.status) {
      case RecorderStatus.idle:
      case RecorderStatus.stopped:
        _controller.arm();
      case RecorderStatus.armed:
        _controller.disarm();
      case RecorderStatus.recording:
        _controller.stopRecording();
      case RecorderStatus.awaitingConsent:
      case RecorderStatus.awaitingDisposition:
        break; // waiting for dialog — ignore taps
    }
  }

  // ── UI helpers ────────────────────────────────────────────────────────────

  String get _statusLabel {
    switch (_controller.status) {
      case RecorderStatus.idle:
        return 'Tap to arm recorder';
      case RecorderStatus.armed:
        return 'Waiting for a call…';
      case RecorderStatus.awaitingConsent:
        return 'Call connected';
      case RecorderStatus.recording:
        return 'Recording • ${_formatDuration(_recordingDuration)}';
      case RecorderStatus.awaitingDisposition:
        return 'Finishing…';
      case RecorderStatus.stopped:
        return _controller.lastSaveDecision == false
            ? 'Recording discarded'
            : 'Recording saved';
    }
  }

  String get _subLabel {
    switch (_controller.status) {
      case RecorderStatus.idle:
        return 'Call recording will begin\nautomatically when a call connects';
      case RecorderStatus.armed:
        return 'Answer a call and you will be\nasked for consent before recording';
      case RecorderStatus.awaitingConsent:
        return 'Consent dialog is open';
      case RecorderStatus.recording:
        return 'Tap the button to stop recording';
      case RecorderStatus.awaitingDisposition:
        return 'Choose to save or discard';
      case RecorderStatus.stopped:
        if (_controller.lastSaveDecision == false) {
          return 'Tap to arm recorder again';
        }
        final path = _controller.recordingPath;
        if (path != null) {
          // Show just the filename for brevity.
          final filename = path.split('/').last;
          return 'Saved: $filename';
        }
        return 'Tap to arm recorder again';
    }
  }

  Color get _accentColor {
    switch (_controller.status) {
      case RecorderStatus.recording:
        return const Color(0xFFFF1744);
      case RecorderStatus.armed:
        return const Color(0xFFFF6D00);
      case RecorderStatus.awaitingConsent:
      case RecorderStatus.awaitingDisposition:
        return const Color(0xFFFFAB00);
      default:
        return Colors.white70;
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isArmed = _controller.status == RecorderStatus.armed ||
        _controller.status == RecorderStatus.awaitingConsent;
    final isRecording = _controller.status == RecorderStatus.recording;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        body: SafeArea(
          child: Stack(
            children: [
              // ── Background radial glow ───────────────────────────────────
              Positioned.fill(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.15),
                      radius: 0.85,
                      colors: [
                        _accentColor.withValues(alpha: isRecording ? 0.12 : 0.06),
                        const Color(0xFF0A0A0A),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Main content ─────────────────────────────────────────────
              Column(
                children: [
                  // App bar area
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 20),
                    child: Row(
                      children: [
                        // App Icon
                        Image.asset('assets/icon.png', width: 28, height: 28),
                        const SizedBox(width: 10),
                        // Logo / app name
                        RichText(
                          text: TextSpan(
                            children: [
                              const TextSpan(
                                text: 'rec',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1,
                                ),
                              ),
                              TextSpan(
                                text: 'ordd',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        // View recordings button
                        IconButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const RecordingsScreen(),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.library_music_outlined,
                            color: Colors.white70,
                          ),
                          tooltip: 'View Recordings',
                        ),
                        const SizedBox(width: 8),
                        // Call state pill
                        _CallStatePill(callState: _controller.callState),
                      ],
                    ),
                  ),

                  const Spacer(flex: 2),

                  // ── Record button ────────────────────────────────────────
                  RecordButton(
                    isArmed: isArmed,
                    isRecording: isRecording,
                    onPressed:
                        _permissionGranted ? _onRecordButtonPressed : () {},
                    size: 220,
                  ),

                  const SizedBox(height: 48),

                  // ── Status labels ────────────────────────────────────────
                  FadeTransition(
                    opacity: _labelOpacity,
                    child: Column(
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 300),
                          style: TextStyle(
                            color: _accentColor,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.1,
                          ),
                          child: Text(_statusLabel),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _subLabel,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.38),
                            fontSize: 13.5,
                            height: 1.55,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),

                  const Spacer(flex: 3),

                  // ── Permission banner (shown if not granted) ─────────────
                  if (!_permissionGranted)
                    _PermissionBanner(
                      onTap: _requestPermission,
                      label: 'Phone & microphone permissions required.',
                    ),

                  const SizedBox(height: 24),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _labelCtrl.dispose();
    _timerCtrl.dispose();
    super.dispose();
  }
}

// ── Supporting widgets ────────────────────────────────────────────────────────

/// Small pill showing the live telephony call state.
class _CallStatePill extends StatelessWidget {
  const _CallStatePill({required this.callState});
  final CallState callState;

  Color get _color {
    switch (callState) {
      case CallState.ringing:
        return const Color(0xFFFF6D00);
      case CallState.offhook:
        return const Color(0xFF00C853);
      default:
        return Colors.white24;
    }
  }

  String get _label {
    switch (callState) {
      case CallState.ringing:
        return 'Ringing';
      case CallState.offhook:
        return 'Active call';
      case CallState.idle:
        return 'No call';
      default:
        return 'Unknown';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _label,
            style: TextStyle(
              color: _color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner shown at the bottom when permissions are not yet granted.
class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({required this.onTap, this.label});
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1616),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: const Color(0xFFFF1744).withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, color: Color(0xFFFF1744), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label ?? 'Phone permission required to detect calls.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Grant',
              style: const TextStyle(
                color: Color(0xFFFF1744),
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
