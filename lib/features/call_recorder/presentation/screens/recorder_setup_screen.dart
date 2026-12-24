import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/preferences/app_preferences_repo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/surface_components.dart';
import '../../domain/entity/recorder_settings.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';

class RecorderSetupScreen extends StatelessWidget {
  const RecorderSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppLocaleCubit, AppLocaleState>(
      builder: (context, localeState) {
        final strings = AppStrings.of(localeState.isArabic);
        final typo = AppTypography.forLanguage(localeState.isArabic);

        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(
            child: Column(
              children: [
                // ── Header ─────────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Row(
                    children: [
                      AppCircleIconButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: strings.backTooltip,
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          strings.engineSetupTitle,
                          style: typo.headlineLg,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: BlocBuilder<CallRecorderCubit, CallRecorderState>(
                    builder: (context, state) {
                      return switch (state) {
                        CallRecorderInitial() || CallRecorderLoading() =>
                          const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.signalCrimson,
                            ),
                          ),
                        CallRecorderError(:final message) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                message,
                                style: typo.bodyMd,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        CallRecorderReady() => _SetupContent(
                            state: state,
                            localeState: localeState,
                            strings: strings,
                            typo: typo,
                          ),
                      };
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SetupContent extends StatelessWidget {
  const _SetupContent({
    required this.state,
    required this.localeState,
    required this.strings,
    required this.typo,
  });

  final CallRecorderReady state;
  final AppLocaleState localeState;
  final AppStrings strings;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CallRecorderCubit>();
    final localeCubit = context.read<AppLocaleCubit>();
    final diag = state.diagnostics;
    final settings = state.settings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        // ── Language Selector Card ─────────────────────────────────────────
        AppSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.translate_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(strings.languageLabel, style: typo.titleMd),
              ),
              AppSegmentedPill<AppLanguage>(
                selected: localeState.language,
                onChanged: localeCubit.setLanguage,
                options: [
                  AppSegmentOption(
                    value: AppLanguage.english,
                    label: strings.languageEnglish,
                    textStyle: const TextStyle(
                      fontFamily: fontInter,
                      fontSize: 12,
                    ),
                  ),
                  AppSegmentOption(
                    value: AppLanguage.arabic,
                    label: strings.languageArabic,
                    textStyle: const TextStyle(
                      fontFamily: fontArabic,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Device Telemetry Banner ────────────────────────────────────────
        AppSurfaceCard(
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.outline),
                ),
                child: const Icon(
                  Icons.smartphone_rounded,
                  color: AppColors.textPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${diag.brand} ${diag.model}',
                      style: typo.titleMd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.deviceMeta(
                        diag.androidRelease,
                        diag.sdkInt,
                        settings.recordingStrategy,
                      ),
                      style: typo.monoSm,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ── Section 1: Non-Root Engine Setup ───────────────────────────────
        _SectionHeader(title: strings.sectionNonRootSetup, typo: typo),
        const SizedBox(height: 10),

        // Shizuku Digital 2-Way Capture card (Tier 1)
        AppSurfaceCard(
          borderColor: diag.isShizukuReady
              ? AppColors.studioEmerald.withValues(alpha: 0.45)
              : AppColors.warmAmber.withValues(alpha: 0.42),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    diag.isShizukuReady
                        ? Icons.verified_user_rounded
                        : Icons.security_rounded,
                    size: 22,
                    color: diag.isShizukuReady
                        ? AppColors.studioEmerald
                        : AppColors.warmAmber,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(strings.shizukuTitle, style: typo.titleMd),
                        Text(strings.shizukuSubtitle, style: typo.bodySm),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppPillBadge(
                    label: diag.isShizukuReady
                        ? strings.shizukuActiveBadge
                        : (diag.isShizukuRunning
                            ? strings.shizukuGrantBadge
                            : (diag.isShizukuInstalled
                                ? strings.shizukuStoppedBadge
                                : strings.shizukuNotInstalledBadge)),
                    backgroundColor: diag.isShizukuReady
                        ? AppColors.studioEmeraldContainer
                        : AppColors.warmAmberContainer,
                    foregroundColor: diag.isShizukuReady
                        ? AppColors.onStudioEmeraldContainer
                        : AppColors.onWarmAmberContainer,
                    borderColor: (diag.isShizukuReady
                            ? AppColors.studioEmerald
                            : AppColors.warmAmber)
                        .withValues(alpha: 0.32),
                    textStyle: typo.labelSm,
                  ),
                ],
              ),
              if (!diag.isShizukuReady) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.outlineSubtle),
                  ),
                  child: Text(strings.shizukuGuide, style: typo.bodySm),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (diag.isShizukuRunning)
                      Expanded(
                        child: AppTactileButton(
                          label: strings.grantAction,
                          variant: AppButtonVariant.primary,
                          minHeight: 44,
                          expand: true,
                          onPressed: cubit.requestShizukuPermission,
                        ),
                      )
                    else
                      Expanded(
                        child: AppTactileButton(
                          label: diag.isShizukuInstalled
                              ? strings.shizukuOpenBtn
                              : strings.shizukuGetBtn,
                          variant: AppButtonVariant.primary,
                          minHeight: 44,
                          expand: true,
                          onPressed: cubit.openShizukuApp,
                        ),
                      ),
                  ],
                ),
              ] else ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: AppColors.outlineSubtle, height: 1),
                ),
                _SwitchRow(
                  label: strings.shizukuToggleTitle,
                  value: settings.useShizukuEngine,
                  typo: typo,
                  onChanged: (v) => cubit.updateSettings(
                    settings.copyWith(useShizukuEngine: v),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Phone & Mic card
        AppSurfaceCard(
          child: Row(
            children: [
              Icon(
                diag.hasCorePermissions && diag.hasNotificationPermission
                    ? Icons.check_circle_rounded
                    : Icons.mic_none_rounded,
                size: 22,
                color: diag.hasCorePermissions && diag.hasNotificationPermission
                    ? AppColors.studioEmerald
                    : AppColors.warmAmber,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(strings.phoneMicTitle, style: typo.titleMd),
                    Text(
                      diag.hasCorePermissions && !diag.hasNotificationPermission
                          ? strings.phoneMicNotifSubtitle
                          : strings.phoneMicSubtitle,
                      style: typo.bodySm,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (diag.hasCorePermissions && diag.hasNotificationPermission)
                AppPillBadge(
                  label: strings.grantedBadge,
                  backgroundColor: AppColors.studioEmeraldContainer,
                  foregroundColor: AppColors.onStudioEmeraldContainer,
                  borderColor:
                      AppColors.studioEmerald.withValues(alpha: 0.32),
                  textStyle: typo.labelSm,
                )
              else
                AppTactileButton(
                  label: strings.grantAction,
                  variant: AppButtonVariant.primary,
                  minHeight: 36,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  onPressed: cubit.requestPermissions,
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Call Audio Helper (Accessibility Service)
        Builder(
          builder: (context) {
            final isHelperOptional = !diag.isAccessibilityEnabled &&
                diag.isShizukuReady &&
                settings.useShizukuEngine;
            return AppSurfaceCard(
              borderColor: diag.isAccessibilityEnabled || isHelperOptional
                  ? AppColors.outline
                  : AppColors.warmAmber.withValues(alpha: 0.42),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        diag.isAccessibilityEnabled
                            ? Icons.check_circle_rounded
                            : (isHelperOptional
                                ? Icons.accessibility_new_rounded
                                : Icons.pending_rounded),
                        size: 22,
                        color: diag.isAccessibilityEnabled
                            ? AppColors.studioEmerald
                            : (isHelperOptional
                                ? AppColors.textSecondary
                                : AppColors.warmAmber),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(strings.helperTitle, style: typo.titleMd),
                            Text(strings.helperSubtitle, style: typo.bodySm),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppPillBadge(
                        label: diag.isAccessibilityEnabled
                            ? strings.activeBadge
                            : (isHelperOptional
                                ? strings.optionalBadge
                                : strings.requiredBadge),
                        backgroundColor: diag.isAccessibilityEnabled
                            ? AppColors.studioEmeraldContainer
                            : (isHelperOptional
                                ? AppColors.surfaceSecondary
                                : AppColors.warmAmberContainer),
                        foregroundColor: diag.isAccessibilityEnabled
                            ? AppColors.onStudioEmeraldContainer
                            : (isHelperOptional
                                ? AppColors.textSecondary
                                : AppColors.onWarmAmberContainer),
                        borderColor: diag.isAccessibilityEnabled
                            ? AppColors.studioEmerald.withValues(alpha: 0.32)
                            : (isHelperOptional
                                ? AppColors.outline
                                : AppColors.warmAmber.withValues(alpha: 0.32)),
                        textStyle: typo.labelSm,
                      ),
                    ],
                  ),
                  if (!diag.isAccessibilityEnabled) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.outlineSubtle),
                      ),
                      child: diag.needsRestrictedSettingsGuide
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(strings.restrictedStep1, style: typo.bodySm),
                                const SizedBox(height: 4),
                                Text(strings.restrictedStep2, style: typo.bodySm),
                              ],
                            )
                          : Text(strings.helperNormalGuide, style: typo.bodySm),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (diag.needsRestrictedSettingsGuide) ...[
                          Expanded(
                            child: AppTactileButton(
                              label: strings.appInfoBtn,
                              variant: AppButtonVariant.secondary,
                              minHeight: 44,
                              expand: true,
                              onPressed: cubit.openAppInfoSettings,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: AppTactileButton(
                            label: strings.enableBtn,
                            variant: isHelperOptional
                                ? AppButtonVariant.secondary
                                : AppButtonVariant.primary,
                            minHeight: 44,
                            expand: true,
                            onPressed: cubit.openAccessibilitySettings,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),

        // Unrestricted Battery card
        AppSurfaceCard(
          child: Row(
            children: [
              Icon(
                diag.isBatteryOptimizationIgnored
                    ? Icons.check_circle_rounded
                    : Icons.battery_alert_rounded,
                size: 22,
                color: diag.isBatteryOptimizationIgnored
                    ? AppColors.studioEmerald
                    : AppColors.warmAmber,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(strings.batteryTitle, style: typo.titleMd),
                    Text(strings.batterySubtitle, style: typo.bodySm),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (diag.isBatteryOptimizationIgnored)
                AppPillBadge(
                  label: strings.allowedBadge,
                  backgroundColor: AppColors.studioEmeraldContainer,
                  foregroundColor: AppColors.onStudioEmeraldContainer,
                  borderColor:
                      AppColors.studioEmerald.withValues(alpha: 0.32),
                  textStyle: typo.labelSm,
                )
              else
                AppTactileButton(
                  label: strings.allowBtn,
                  variant: AppButtonVariant.amberOutline,
                  minHeight: 36,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  onPressed: cubit.requestIgnoreBatteryOptimizations,
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ── Section 2: OEM Native Auto-Import ──────────────────────────────
        _SectionHeader(title: strings.sectionOemImport, typo: typo),
        const SizedBox(height: 10),
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      diag.suggestedOemBrandLabel,
                      style: typo.titleMd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppPillBadge(
                    label: diag.hasOemFolderLinked
                        ? strings.linkedBadge
                        : strings.notLinkedBadge,
                    backgroundColor: diag.hasOemFolderLinked
                        ? AppColors.studioEmeraldContainer
                        : AppColors.surfaceSecondary,
                    foregroundColor: diag.hasOemFolderLinked
                        ? AppColors.onStudioEmeraldContainer
                        : AppColors.textSecondary,
                    borderColor: diag.hasOemFolderLinked
                        ? AppColors.studioEmerald.withValues(alpha: 0.32)
                        : AppColors.outline,
                    textStyle: typo.labelSm,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (diag.hasOemFolderLinked)
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${strings.linkedBadge}:', style: typo.bodySm),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        diag.oemFolderLabel ?? 'Call',
                        style: typo.monoSm,
                      ),
                    ),
                  ],
                )
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    diag.suggestedOemFolderPath,
                    style: typo.monoSm,
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: AppTactileButton(
                      label: diag.hasOemFolderLinked
                          ? strings.changeFolderBtn
                          : strings.linkFolderBtn,
                      variant: AppButtonVariant.primary,
                      minHeight: 44,
                      expand: true,
                      onPressed: cubit.pickOemFolder,
                    ),
                  ),
                  if (diag.hasOemFolderLinked) ...[
                    const SizedBox(width: 8),
                    AppTactileButton(
                      label: strings.syncNowBtn,
                      variant: AppButtonVariant.secondary,
                      isLoading: state.isSyncingOem,
                      minHeight: 44,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onPressed: state.isSyncingOem
                          ? null
                          : cubit.syncOemRecordingsNow,
                    ),
                    const SizedBox(width: 4),
                    AppTactileButton(
                      label: strings.unlinkBtn,
                      variant: AppButtonVariant.tertiary,
                      minHeight: 44,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      onPressed: cubit.clearOemFolder,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text(
                strings.recordingStrategyLabel,
                style: typo.labelMd.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              AppSegmentedPill<RecordingStrategy>(
                expand: true,
                selected: settings.recordingStrategy,
                onChanged: (next) => cubit.updateSettings(
                  settings.copyWith(recordingStrategy: next),
                ),
                options: RecordingStrategy.values
                    .map(
                      (strategy) => AppSegmentOption(
                        value: strategy,
                        label: strings.strategyShortLabel(strategy),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ── Section 3: Audio Engine Tuning ─────────────────────────────────
        _SectionHeader(title: strings.sectionAudioTuning, typo: typo),
        const SizedBox(height: 10),
        AppSurfaceCard(
          child: Column(
            children: [
              _SwitchRow(
                label: strings.autoRecordTitle,
                value: settings.autoRecordOnConnect,
                typo: typo,
                onChanged: (v) => cubit.updateSettings(
                  settings.copyWith(autoRecordOnConnect: v),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: AppColors.outlineSubtle, height: 1),
              ),
              _SwitchRow(
                label: strings.askConsentTitle,
                value: settings.askConsentBeforeArming,
                typo: typo,
                onChanged: (v) => cubit.updateSettings(
                  settings.copyWith(askConsentBeforeArming: v),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: AppColors.outlineSubtle, height: 1),
              ),
              _InlineDropdownRow<AudioSourceMode>(
                label: strings.audioSourceTitle,
                value: settings.audioSourceMode,
                items: AudioSourceMode.values,
                labelOf: strings.audioSourceLabel,
                typo: typo,
                onChanged: (next) {
                  if (next != null) {
                    cubit.updateSettings(
                      settings.copyWith(audioSourceMode: next),
                    );
                  }
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: AppColors.outlineSubtle, height: 1),
              ),
              _InlineDropdownRow<SpeakerFallbackMode>(
                label: strings.speakerFallbackTitle,
                value: settings.speakerFallbackMode,
                items: SpeakerFallbackMode.values,
                labelOf: strings.speakerFallbackLabel,
                typo: typo,
                onChanged: (next) {
                  if (next != null) {
                    cubit.updateSettings(
                      settings.copyWith(speakerFallbackMode: next),
                    );
                  }
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(color: AppColors.outlineSubtle, height: 1),
              ),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          strings.voiceBoostTitle,
                          style: typo.bodyMd.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${settings.gainLevel.toStringAsFixed(1)}×',
                            style: typo.monoSm.copyWith(
                              color: AppColors.signalCrimson,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppToggleSwitch(
                    value: settings.autoGainEnabled,
                    semanticLabel: strings.voiceBoostTitle,
                    onChanged: (v) => cubit.updateSettings(
                      settings.copyWith(autoGainEnabled: v),
                    ),
                  ),
                ],
              ),
              if (settings.autoGainEnabled) ...[
                const SizedBox(height: 8),
                _GainSlider(
                  value: settings.gainLevel.clamp(1.0, 6.0),
                  typo: typo,
                  onCommitted: (v) => cubit.updateSettings(
                    settings.copyWith(gainLevel: v),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Non-root Bluetooth/Headset Footer Callout ──────────────────────
        Builder(
          builder: (context) {
            final shizukuActive =
                diag.isShizukuReady && settings.useShizukuEngine;
            final accentColor =
                shizukuActive ? AppColors.studioEmerald : AppColors.warmAmber;
            final bgColor = shizukuActive
                ? AppColors.studioEmeraldContainer
                : AppColors.warmAmberContainer;
            final fgColor = shizukuActive
                ? AppColors.onStudioEmeraldContainer
                : AppColors.onWarmAmberContainer;

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: bgColor.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      shizukuActive
                          ? Icons.bluetooth_connected_rounded
                          : Icons.bluetooth_disabled_rounded,
                      size: 18,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      shizukuActive
                          ? strings.shizukuBluetoothActiveNote
                          : strings.nonRootBluetoothNote,
                      style: typo.bodySm.copyWith(color: fgColor),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.typo});

  final String title;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: typo.labelMd.copyWith(
          color: AppColors.textSecondary,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.typo,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final AppTypography typo;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: typo.bodyMd.copyWith(color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(width: 12),
          AppToggleSwitch(
            value: value,
            semanticLabel: label,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _GainSlider extends StatefulWidget {
  const _GainSlider({
    required this.value,
    required this.typo,
    required this.onCommitted,
  });

  final double value;
  final AppTypography typo;
  final ValueChanged<double> onCommitted;

  @override
  State<_GainSlider> createState() => _GainSliderState();
}

class _GainSliderState extends State<_GainSlider> {
  double? _dragValue;

  @override
  void didUpdateWidget(covariant _GainSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _dragValue = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = (_dragValue ?? widget.value).clamp(1.0, 6.0);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          Text('1.0×', style: widget.typo.monoSm),
          Expanded(
            child: Slider(
              min: 1.0,
              max: 6.0,
              divisions: 10,
              value: current,
              onChanged: (v) => setState(() => _dragValue = v),
              onChangeEnd: (v) {
                setState(() => _dragValue = null);
                widget.onCommitted(v);
              },
            ),
          ),
          Text('6.0×', style: widget.typo.monoSm),
        ],
      ),
    );
  }
}

class _InlineDropdownRow<T> extends StatelessWidget {
  const _InlineDropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.typo,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final AppTypography typo;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: typo.bodyMd.copyWith(color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(width: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 2, 8, 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.outline),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isDense: true,
                isExpanded: false,
                dropdownColor: AppColors.surfaceModal,
                borderRadius: BorderRadius.circular(16),
                icon: const Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                items: items
                    .map(
                      (item) => DropdownMenuItem<T>(
                        value: item,
                        child: Text(
                          labelOf(item),
                          style: typo.labelMd.copyWith(
                            color: AppColors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
