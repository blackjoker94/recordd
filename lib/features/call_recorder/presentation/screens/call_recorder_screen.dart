import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/duration_formatter.dart';
import '../../../../core/widgets/recordd_logo.dart';
import '../../../../core/widgets/surface_components.dart';
import '../../../recordings/presentation/cubit/recordings_cubit.dart';
import '../../../recordings/presentation/screens/recordings_screen.dart';
import '../../domain/entity/call_state.dart';
import '../../domain/entity/recorder_settings.dart';
import '../../domain/entity/recording_entity.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';
import '../widgets/consent_dialog.dart';
import '../widgets/record_button.dart';
import '../widgets/setup_health_sheet.dart';
import '../widgets/wireless_setup_sheet.dart';
import 'onboarding_wizard_screen.dart';
import 'recorder_setup_screen.dart';

class CallRecorderScreen extends StatefulWidget {
  const CallRecorderScreen({super.key});

  @override
  State<CallRecorderScreen> createState() => _CallRecorderScreenState();
}

class _CallRecorderScreenState extends State<CallRecorderScreen>
    with WidgetsBindingObserver {
  bool _isHandlingRecordTap = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final langCode = context.read<AppLocaleCubit>().state.language.code;
      context.read<CallRecorderCubit>().setNativeLanguage(langCode);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<CallRecorderCubit>().onAppResumed();
    }
  }

  Future<void> _onRecordButtonPressed(
    BuildContext context,
    CallRecorderReady state,
    AppStrings strings,
  ) async {
    if (_isHandlingRecordTap) return;
    _isHandlingRecordTap = true;
    try {
      HapticFeedback.mediumImpact();
      final cubit = context.read<CallRecorderCubit>();

      switch (state.snapshot.engineStatus) {
        case RecorderEngineStatus.recording:
          await cubit.stopRecordingNow();
        case RecorderEngineStatus.armed:
          await cubit.disarm();
        case RecorderEngineStatus.idle:
        case RecorderEngineStatus.error:
          var currentState = state;
          if (!currentState.diagnostics.hasCorePermissions) {
            await cubit.requestPermissions();
            if (!context.mounted) return;
            final nextState = cubit.state;
            if (nextState is! CallRecorderReady ||
                !nextState.diagnostics.hasCorePermissions) {
              return;
            }
            currentState = nextState;
          }
          if (currentState.settings.askConsentBeforeArming) {
            final decision =
                await showConsentDialog(context, strings: strings);
            if (!decision.confirmed || !context.mounted) return;
            if (decision.dontAskAgain) {
              await cubit.updateSettings(
                currentState.settings.copyWith(askConsentBeforeArming: false),
              );
              if (!context.mounted) return;
            }
          }
          await cubit.arm();
      }
    } finally {
      _isHandlingRecordTap = false;
    }
  }

  String _localizeBanner(RecorderBanner banner, AppStrings strings) {
    return switch (banner) {
      PermissionsRequiredBanner() => strings.permissionsRequiredBanner,
      PermissionsDeniedBanner() => strings.permissionsDeniedBanner,
      WifiRequiredBanner() => strings.wifiRequiredBanner,
      DeveloperOptionsRequiredBanner() =>
        strings.developerOptionsRequiredBanner,
      WirelessDebuggingNeededBanner() => strings.wirelessDebuggingNeededBanner,
      NotificationPermissionRequiredBanner() =>
        strings.notificationPermissionRequiredBanner,
      RebootRestoredBanner() => strings.rebootRestoredBanner,
      WirelessPairingStartedBanner() => strings.wirelessPairingStartedBanner,
      WirelessEngineStartedBanner() => strings.wirelessEngineStartedBanner,
      WirelessPairedNotStartedBanner() =>
        strings.wirelessPairedNotStartedBanner,
      WirelessEngineStoppedBanner() => strings.wirelessEngineStoppedBanner,
      WirelessInvalidInputBanner() => strings.wirelessInvalidInputBanner,
      OemFolderLinkedBanner(:final label) =>
        strings.oemFolderLinkedBanner(label),
      OemSyncResultBanner(:final count) => count == 0
          ? strings.oemSyncEmptyBanner
          : strings.oemSyncImportedBanner(count),
      RecordingSavedBanner(
        :final isOem,
        :final wasSilenced,
        :final isLive,
      ) =>
        strings.recordingSavedBanner(
          isOem: isOem,
          wasSilenced: wasSilenced,
          isLive: isLive,
        ),
      UnexpectedErrorBanner() => strings.genericErrorBanner,
      ErrorMessageBanner(:final message) => message,
    };
  }

  void _openSetup(BuildContext context) {
    if (!context.mounted) return;
    final cubit = context.read<CallRecorderCubit>();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: const RecorderSetupScreen(),
        ),
      ),
    );
  }

  Future<void> _openRecordings(
    BuildContext context, {
    String? initialExpandedId,
  }) async {
    final cubit = context.read<CallRecorderCubit>();
    final current = cubit.state;
    final showOemSync = current is CallRecorderReady &&
        current.diagnostics.hasOemFolderLinked;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider(
          create: (_) => getIt<RecordingsCubit>()..loadRecordings(),
          child: RecordingsScreen(
            initialExpandedId: initialExpandedId,
            showOemSyncButton: showOemSync,
            onFixAudio: () => _openSetup(context),
          ),
        ),
      ),
    );
    if (mounted) {
      await cubit.refreshLatestRecording();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: BlocBuilder<AppLocaleCubit, AppLocaleState>(
        builder: (context, localeState) {
          final strings = AppStrings.of(localeState.isArabic);
          final typo = AppTypography.forLanguage(localeState.isArabic);

          return BlocConsumer<CallRecorderCubit, CallRecorderState>(
            listenWhen: (prev, curr) {
              if (curr is! CallRecorderReady) return false;
              final prevBanner =
                  prev is CallRecorderReady ? prev.banner : null;
              final prevResume = prev is CallRecorderReady
                  ? prev.pendingResumeAfterReboot
                  : false;
              final prevQuickArm =
                  prev is CallRecorderReady ? prev.pendingQuickArm : false;
              return (curr.banner != null && curr.banner != prevBanner) ||
                  (curr.pendingResumeAfterReboot && !prevResume) ||
                  (curr.pendingQuickArm && !prevQuickArm);
            },
            listener: (context, state) {
              if (state is CallRecorderReady && state.banner != null) {
                final text = _localizeBanner(state.banner!, strings);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(text)),
                  );
                context.read<CallRecorderCubit>().clearBannerMessage();
              }
              if (state is CallRecorderReady &&
                  state.pendingResumeAfterReboot) {
                context
                    .read<CallRecorderCubit>()
                    .clearPendingResumeAfterReboot();
                showWirelessSetupSheet(context);
              }
              if (state is CallRecorderReady && state.pendingQuickArm) {
                context.read<CallRecorderCubit>().clearPendingQuickArm();
                if (!state.showOnboarding &&
                    (state.snapshot.engineStatus == RecorderEngineStatus.idle ||
                        state.snapshot.engineStatus ==
                            RecorderEngineStatus.error)) {
                  _onRecordButtonPressed(context, state, strings);
                }
              }
            },
            builder: (context, state) {
              return switch (state) {
                CallRecorderInitial() || CallRecorderLoading() =>
                  const Scaffold(
                    backgroundColor: AppColors.canvas,
                    body: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.signalCrimson,
                      ),
                    ),
                  ),
                CallRecorderError(:final message) => Scaffold(
                    backgroundColor: AppColors.canvas,
                    body: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AppColors.signalCrimson,
                              size: 42,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              message,
                              style: typo.bodyMd,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            AppTactileButton(
                              label: strings.retry,
                              variant: AppButtonVariant.primary,
                              onPressed: () =>
                                  context.read<CallRecorderCubit>().initialize(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                CallRecorderReady() => state.showOnboarding
                    ? const OnboardingWizardScreen()
                    : _ReadyView(
                        state: state,
                        strings: strings,
                        typo: typo,
                        onRecordPressed: () =>
                            _onRecordButtonPressed(context, state, strings),
                        onOpenSetup: () => _openSetup(context),
                        onOpenHealthCheck: () => showSetupHealthSheet(context),
                        onOpenWirelessSheet: () =>
                            showWirelessSetupSheet(context),
                        onOpenRecordings: () => _openRecordings(context),
                        onOpenLatestRecording: (id) =>
                            _openRecordings(context, initialExpandedId: id),
                      ),
              };
            },
          );
        },
      ),
    );
  }
}

class _ReadyView extends StatelessWidget {
  const _ReadyView({
    required this.state,
    required this.strings,
    required this.typo,
    required this.onRecordPressed,
    required this.onOpenSetup,
    required this.onOpenHealthCheck,
    required this.onOpenWirelessSheet,
    required this.onOpenRecordings,
    required this.onOpenLatestRecording,
  });

  final CallRecorderReady state;
  final AppStrings strings;
  final AppTypography typo;
  final VoidCallback onRecordPressed;
  final VoidCallback onOpenSetup;
  final VoidCallback onOpenHealthCheck;
  final VoidCallback onOpenWirelessSheet;
  final VoidCallback onOpenRecordings;
  final ValueChanged<String> onOpenLatestRecording;

  @override
  Widget build(BuildContext context) {
    final snapshot = state.snapshot;
    final diag = state.diagnostics;
    final isArmed = snapshot.engineStatus == RecorderEngineStatus.armed;
    final isRecording = snapshot.engineStatus == RecorderEngineStatus.recording;
    final pendingSteps = diag.pendingEffectiveSteps(state.settings);
    final needsRebootWireless = diag.needsWirelessReactivation &&
        state.settings.useWirelessEngine &&
        state.settings.recordingStrategy != RecordingStrategy.oemOnly;
    final showRebootBanner =
        diag.wasArmedBeforeReboot && !isRecording && (needsRebootWireless || !isArmed);

    final ambientColor = isRecording
        ? AppColors.signalCrimson
        : (isArmed ? AppColors.warmAmber : Colors.transparent);

    final actionLabel = switch (snapshot.engineStatus) {
      RecorderEngineStatus.recording => strings.triggerStopLabel,
      RecorderEngineStatus.armed => strings.triggerArmedLabel,
      RecorderEngineStatus.idle ||
      RecorderEngineStatus.error =>
        strings.triggerIdleLabel,
    };

    final semanticsLabel = switch (snapshot.engineStatus) {
      RecorderEngineStatus.recording => strings.triggerStopSemantics,
      RecorderEngineStatus.armed => strings.triggerArmedSemantics,
      RecorderEngineStatus.idle ||
      RecorderEngineStatus.error =>
        strings.triggerIdleSemantics,
    };

    final subLabel = switch (snapshot.engineStatus) {
      RecorderEngineStatus.idle => strings.subIdle,
      RecorderEngineStatus.armed =>
        state.settings.recordingStrategy == RecordingStrategy.oemOnly
            ? strings.subArmedOem
            : (state.settings.autoRecordOnConnect
                ? strings.subArmedAuto
                : strings.subArmedManual),
      RecorderEngineStatus.recording => strings.subRecordingFallback,
      RecorderEngineStatus.error =>
        snapshot.warningMessage ?? strings.subErrorFallback,
    };

    final showSilencedFallbackPill = isRecording &&
        snapshot.warningMessage == null &&
        state.settings.speakerFallbackMode == SpeakerFallbackMode.whenSilenced;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.1),
                    radius: 0.8,
                    colors: [
                      ambientColor.withValues(alpha: isRecording ? 0.1 : 0.05),
                      AppColors.canvas,
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                            // ── Top App Bar ────────────────────────────────
                            Row(
                              children: [
                                const RecorddWordmark(iconSize: 24, fontSize: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: _CallStatePill(
                                      callState: snapshot.callState,
                                      strings: strings,
                                      typo: typo,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                AppCircleIconButton(
                                  icon: Icons.graphic_eq_rounded,
                                  tooltip: strings.recordingsTooltip,
                                  onPressed: onOpenRecordings,
                                ),
                                const SizedBox(width: 8),
                                AppCircleIconButton(
                                  icon: Icons.tune_rounded,
                                  tooltip: strings.setupTooltip,
                                  showAmberBadge: pendingSteps > 0,
                                  onPressed: onOpenSetup,
                                ),
                              ],
                            ),

                            // ── Centerpiece Stage ──────────────────────────
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  RecordButton(
                                    isArmed: isArmed,
                                    isRecording: isRecording,
                                    actionLabel: actionLabel,
                                    semanticsLabel: semanticsLabel,
                                    onPressed: onRecordPressed,
                                    size: 220,
                                  ),
                                  const SizedBox(height: 16),
                                  _StatusHeadline(
                                    status: snapshot.engineStatus,
                                    recordingStartedAtMs:
                                        snapshot.recordingStartedAtMs,
                                    strings: strings,
                                    typo: typo,
                                  ),
                                  const SizedBox(height: 8),
                                  if (isRecording &&
                                      (snapshot.callerName != null ||
                                          snapshot.callerNumber != null))
                                    _CallerMetaRow(
                                      callerName: snapshot.callerName,
                                      callerNumber: snapshot.callerNumber,
                                      typo: typo,
                                    )
                                  else
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Text(
                                        subLabel,
                                        style: typo.bodyMd,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),

                                  if (isRecording) ...[
                                    const SizedBox(height: 14),
                                    AppTactileButton(
                                      label: snapshot.isSpeakerphoneOn
                                          ? strings.speakerOn
                                          : strings.speakerOff,
                                      variant: AppButtonVariant.secondary,
                                      icon: snapshot.isSpeakerphoneOn
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_off_rounded,
                                      minHeight: 40,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      onPressed: () => context
                                          .read<CallRecorderCubit>()
                                          .toggleSpeakerphone(),
                                    ),
                                  ],

                                  const SizedBox(height: 20),

                                  // ── Single Plain Health Status Pill ─────
                                  _buildHealthOrCapturePill(
                                    context,
                                    isRecording: isRecording,
                                    pendingSteps: pendingSteps,
                                  ),

                                  if (snapshot.warningMessage != null) ...[
                                    const SizedBox(height: 14),
                                    _AmberNotePill(
                                      icon: Icons.warning_amber_rounded,
                                      text: snapshot.warningMessage!,
                                      typo: typo,
                                    ),
                                  ] else if (showSilencedFallbackPill) ...[
                                    const SizedBox(height: 14),
                                    _AmberNotePill(
                                      icon: Icons.info_outline_rounded,
                                      text: strings.silencedFallbackNote,
                                      typo: typo,
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // ── Bottom Priority Slot ───────────────────────
                            if (!diag.hasCorePermissions)
                              _ActionBanner(
                                icon: Icons.lock_outline_rounded,
                                color: AppColors.signalCrimson,
                                backgroundColor: AppColors
                                    .signalCrimsonContainer
                                    .withValues(alpha: 0.65),
                                textColor: AppColors.onSignalCrimsonContainer,
                                label: strings.permissionsBannerLabel,
                                actionLabel: strings.grantAction,
                                typo: typo,
                                onTap: () => context
                                    .read<CallRecorderCubit>()
                                    .requestPermissions(),
                              )
                            else if (showRebootBanner)
                              _RebootRecoveryBanner(
                                label: needsRebootWireless
                                    ? strings.rebootWirelessTitle
                                    : strings.rebootStandardTitle,
                                actionLabel: needsRebootWireless
                                    ? strings.reactivateAction
                                    : strings.triggerIdleLabel,
                                dismissTooltip: strings.close,
                                typo: typo,
                                onAction: () {
                                  if (needsRebootWireless) {
                                    onOpenWirelessSheet();
                                  } else {
                                    onRecordPressed();
                                  }
                                },
                                onDismiss: () => context
                                    .read<CallRecorderCubit>()
                                    .dismissRebootReminder(),
                              )
                            else if (pendingSteps > 0)
                              _ActionBanner(
                                icon: Icons.warning_amber_rounded,
                                color: AppColors.warmAmber,
                                backgroundColor: AppColors.warmAmberContainer
                                    .withValues(alpha: 0.6),
                                textColor: AppColors.onWarmAmberContainer,
                                label:
                                    strings.pendingStepsBanner(pendingSteps),
                                actionLabel: strings.setupAction,
                                typo: typo,
                                onTap: onOpenHealthCheck,
                              )
                            else if (state.latestRecording != null)
                              _LastCapturedMiniBar(
                                recording: state.latestRecording!,
                                strings: strings,
                                typo: typo,
                                onTap: () => onOpenLatestRecording(
                                  state.latestRecording!.id,
                                ),
                              )
                            else
                              const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthOrCapturePill(
    BuildContext context, {
    required bool isRecording,
    required int pendingSteps,
  }) {
    final diag = state.diagnostics;
    final snapshot = state.snapshot;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    if (isRecording && snapshot.activeAudioSource != null) {
      final dotColor = snapshot.isSilenced
          ? AppColors.warmAmber
          : AppColors.studioEmerald;
      return AppPillBadge(
        dotColor: dotColor,
        label: strings.plainAudioSourceLabel(snapshot.activeAudioSource!),
        backgroundColor: snapshot.isSilenced
            ? AppColors.warmAmberContainer
            : AppColors.studioEmeraldContainer,
        foregroundColor: snapshot.isSilenced
            ? AppColors.onWarmAmberContainer
            : AppColors.onStudioEmeraldContainer,
        borderColor: dotColor.withValues(alpha: 0.32),
        textStyle: typo.labelSm,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      );
    }

    final isHealthy = pendingSteps == 0;
    final accent = isHealthy ? AppColors.studioEmerald : AppColors.warmAmber;
    final bg = isHealthy
        ? AppColors.studioEmeraldContainer.withValues(alpha: 0.65)
        : AppColors.warmAmberContainer.withValues(alpha: 0.6);
    final fg = isHealthy
        ? AppColors.onStudioEmeraldContainer
        : AppColors.onWarmAmberContainer;

    final label = !isHealthy
        ? strings.healthPillNeedsStep(pendingSteps)
        : (diag.isWirelessEffectivelyActive(state.settings)
            ? strings.healthPillHdActive
            : (diag.hasOemFolderLinked
                ? strings.healthPillPhoneRecorder
                : strings.healthPillReady));

    return Material(
      color: bg,
      shape: StadiumBorder(
        side: BorderSide(color: accent.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onOpenHealthCheck,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typo.labelSm.copyWith(color: fg),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                isRtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 16,
                color: fg,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusHeadline extends StatefulWidget {
  const _StatusHeadline({
    required this.status,
    required this.recordingStartedAtMs,
    required this.strings,
    required this.typo,
  });

  final RecorderEngineStatus status;
  final int? recordingStartedAtMs;
  final AppStrings strings;
  final AppTypography typo;

  @override
  State<_StatusHeadline> createState() => _StatusHeadlineState();
}

class _StatusHeadlineState extends State<_StatusHeadline> {
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant _StatusHeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status ||
        oldWidget.recordingStartedAtMs != widget.recordingStartedAtMs) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (widget.status == RecorderEngineStatus.recording &&
        widget.recordingStartedAtMs != null) {
      _updateElapsed();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _updateElapsed();
      });
    } else {
      _elapsed = Duration.zero;
    }
  }

  void _updateElapsed() {
    final startMs = widget.recordingStartedAtMs;
    if (startMs == null) return;
    final diff = DateTime.now().millisecondsSinceEpoch - startMs;
    setState(() {
      _elapsed = Duration(milliseconds: diff < 0 ? 0 : diff);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.status == RecorderEngineStatus.recording) {
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            widget.strings.statusRecordingWord,
            style: widget.typo.headlineMd,
          ),
          Text(
            '•',
            style: widget.typo.headlineMd
                .copyWith(color: AppColors.textSecondary),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              formatDuration(_elapsed),
              style: widget.typo.monoMd.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      );
    }

    final text = switch (widget.status) {
      RecorderEngineStatus.idle => widget.strings.statusIdleHeadline,
      RecorderEngineStatus.armed => widget.strings.statusArmedHeadline,
      RecorderEngineStatus.recording => widget.strings.statusRecordingWord,
      RecorderEngineStatus.error => widget.strings.statusErrorHeadline,
    };

    return Text(
      text,
      style: widget.typo.headlineMd.copyWith(
        color: widget.status == RecorderEngineStatus.error
            ? AppColors.signalCrimson
            : AppColors.textPrimary,
      ),
      textAlign: TextAlign.center,
    );
  }
}

class _CallerMetaRow extends StatelessWidget {
  const _CallerMetaRow({
    required this.callerName,
    required this.callerNumber,
    required this.typo,
  });

  final String? callerName;
  final String? callerNumber;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        if (callerName != null) Text(callerName!, style: typo.titleMd),
        if (callerName != null && callerNumber != null)
          Text('•', style: typo.bodyMd),
        if (callerNumber != null)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              callerNumber!,
              style: typo.monoMd.copyWith(color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }
}

class _CallStatePill extends StatelessWidget {
  const _CallStatePill({
    required this.callState,
    required this.strings,
    required this.typo,
  });

  final CallState callState;
  final AppStrings strings;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    final (Color dotColor, Color fgColor) = switch (callState) {
      CallState.ringing => (AppColors.warmAmber, AppColors.textPrimary),
      CallState.offhook => (AppColors.signalCrimson, AppColors.textPrimary),
      CallState.idle ||
      CallState.unknown =>
        (AppColors.textMuted, AppColors.textSecondary),
    };

    return AppPillBadge(
      label: strings.callStateLabel(callState),
      dotColor: dotColor,
      backgroundColor: AppColors.surface,
      foregroundColor: fgColor,
      borderColor: AppColors.outline,
      textStyle: typo.labelSm,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    );
  }
}

class _AmberNotePill extends StatelessWidget {
  const _AmberNotePill({
    required this.icon,
    required this.text,
    required this.typo,
  });

  final IconData icon;
  final String text;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.warmAmberContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.warmAmber.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.warmAmber),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: typo.bodySm.copyWith(
                color: AppColors.onWarmAmberContainer,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBanner extends StatelessWidget {
  const _ActionBanner({
    required this.icon,
    required this.color,
    required this.backgroundColor,
    required this.textColor,
    required this.label,
    required this.actionLabel,
    required this.typo,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final Color textColor;
  final String label;
  final String actionLabel;
  final AppTypography typo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      onTap: onTap,
      backgroundColor: backgroundColor,
      borderColor: color.withValues(alpha: 0.35),
      borderRadius: 16,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: typo.bodySm.copyWith(color: textColor),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: typo.labelMd.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                color: color,
                size: 18,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RebootRecoveryBanner extends StatelessWidget {
  const _RebootRecoveryBanner({
    required this.label,
    required this.actionLabel,
    required this.dismissTooltip,
    required this.typo,
    required this.onAction,
    required this.onDismiss,
  });

  final String label;
  final String actionLabel;
  final String dismissTooltip;
  final AppTypography typo;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      backgroundColor: AppColors.warmAmberContainer.withValues(alpha: 0.6),
      borderColor: AppColors.warmAmber.withValues(alpha: 0.42),
      borderRadius: 16,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
      child: Row(
        children: [
          const Icon(
            Icons.refresh_rounded,
            color: AppColors.warmAmber,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: typo.bodySm.copyWith(color: AppColors.onWarmAmberContainer),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.warmAmber,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  actionLabel,
                  style: typo.labelMd.copyWith(
                    color: AppColors.canvas,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: dismissTooltip,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.onWarmAmberContainer,
            ),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _LastCapturedMiniBar extends StatelessWidget {
  const _LastCapturedMiniBar({
    required this.recording,
    required this.strings,
    required this.typo,
    required this.onTap,
  });

  final RecordingEntity recording;
  final AppStrings strings;
  final AppTypography typo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isOem = recording.source == RecordingSource.oemNative;
    final caller = recording.callerName ??
        recording.callerNumber ??
        strings.unknownCaller;
    final badgeBg = isOem
        ? AppColors.studioEmeraldContainer
        : AppColors.signalCrimsonContainer;
    final badgeFg =
        isOem ? AppColors.studioEmerald : AppColors.signalCrimson;

    return AppSurfaceCard(
      onTap: onTap,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: badgeBg,
              border: Border.all(color: badgeFg.withValues(alpha: 0.35)),
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              size: 18,
              color: badgeFg,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.lastCallLabel(caller),
                  style: typo.labelMd.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  strings.formatTimestamp(recording.timestamp),
                  style: typo.bodySm,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              formatDuration(recording.duration),
              style: typo.monoSm.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
