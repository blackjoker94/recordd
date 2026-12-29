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
import '../widgets/manual_pairing_dialog.dart';
import '../widgets/setup_health_sheet.dart';
import '../widgets/wireless_setup_sheet.dart';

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
                        CallRecorderReady() => _SettingsContent(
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

class _SettingsContent extends StatefulWidget {
  const _SettingsContent({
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
  State<_SettingsContent> createState() => _SettingsContentState();
}

class _SettingsContentState extends State<_SettingsContent> {
  bool _advancedExpanded = false;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CallRecorderCubit>();
    final localeCubit = context.read<AppLocaleCubit>();
    final state = widget.state;
    final diag = state.diagnostics;
    final settings = state.settings;
    final strings = widget.strings;
    final typo = widget.typo;

    final isWirelessReady = diag.isWirelessEngineReady;
    final isWirelessSupported = diag.isWirelessEngineSupported;
    final isHelperOptional = !diag.isAccessibilityEnabled &&
        diag.isWirelessEngineReady &&
        settings.useWirelessEngine;

    final permsAndBatteryPending =
        (diag.hasCorePermissions && diag.hasNotificationPermission ? 0 : 1) +
            (diag.isBatteryOptimizationIgnored ? 0 : 1);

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
                selected: widget.localeState.language,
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

        // ── Quick Actions Row (Wizard + Health Check) ──────────────────────
        Row(
          children: [
            Expanded(
              child: AppTactileButton(
                label: strings.quickSetupGuideBtn,
                icon: Icons.auto_fix_high_rounded,
                variant: AppButtonVariant.secondary,
                expand: true,
                minHeight: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                onPressed: () {
                  cubit.reopenOnboarding();
                  Navigator.of(context).pop();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppTactileButton(
                label: strings.checkMySetupBtn,
                icon: Icons.verified_outlined,
                variant: AppButtonVariant.secondary,
                expand: true,
                minHeight: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                onPressed: () => showSetupHealthSheet(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Essential 1: HD Two-Way Recording ──────────────────────────────
        AppSurfaceCard(
          onTap: isWirelessSupported
              ? () => showWirelessSetupSheet(context)
              : null,
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isWirelessReady
                      ? AppColors.studioEmeraldContainer
                      : AppColors.surfaceSecondary,
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 20,
                  color: isWirelessReady
                      ? AppColors.studioEmerald
                      : AppColors.warmAmber,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(strings.wirelessEngineTitle, style: typo.titleMd),
                    const SizedBox(height: 2),
                    Text(strings.wirelessEngineSubtitle, style: typo.bodySm),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppPillBadge(
                label: isWirelessReady
                    ? (settings.useWirelessEngine
                        ? strings.wirelessActiveBadge
                        : strings.wirelessPausedBadge)
                    : (diag.isWirelessPairingActive
                        ? strings.wirelessPairingBadge
                        : (diag.isWirelessPaired
                            ? strings.wirelessReadyToStartBadge
                            : (isWirelessSupported
                                ? strings.wirelessNotPairedBadge
                                : strings.wirelessAndroid11Badge))),
                backgroundColor: isWirelessReady && settings.useWirelessEngine
                    ? AppColors.studioEmeraldContainer
                    : (isWirelessSupported
                        ? AppColors.warmAmberContainer
                        : AppColors.surfaceSecondary),
                foregroundColor: isWirelessReady && settings.useWirelessEngine
                    ? AppColors.onStudioEmeraldContainer
                    : (isWirelessSupported
                        ? AppColors.onWarmAmberContainer
                        : AppColors.textSecondary),
                borderColor: (isWirelessReady && settings.useWirelessEngine
                        ? AppColors.studioEmerald
                        : (isWirelessSupported
                            ? AppColors.warmAmber
                            : AppColors.outline))
                    .withValues(alpha: 0.35),
                textStyle: typo.labelSm,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Essential 2: Phone Built-in Recorder ───────────────────────────
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surfaceSecondary,
                    ),
                    child: Icon(
                      Icons.folder_special_rounded,
                      size: 20,
                      color: diag.hasOemFolderLinked
                          ? AppColors.studioEmerald
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(strings.oemCardTitle, style: typo.titleMd),
                        const SizedBox(height: 2),
                        Text(
                          diag.hasOemFolderLinked
                              ? strings.oemCardAutoSavesSubtitle(
                                  diag.oemFolderLabel ??
                                      diag.suggestedOemFolderPath,
                                )
                              : diag.suggestedOemFolderPath,
                          style: typo.bodySm,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppTactileButton(
                      label: diag.hasOemFolderLinked
                          ? strings.changeFolderBtn
                          : strings.linkFolderBtn,
                      variant: diag.hasOemFolderLinked
                          ? AppButtonVariant.secondary
                          : AppButtonVariant.primary,
                      minHeight: 42,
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
                      minHeight: 42,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      onPressed: state.isSyncingOem
                          ? null
                          : cubit.syncOemRecordingsNow,
                    ),
                    const SizedBox(width: 4),
                    AppTactileButton(
                      label: strings.unlinkBtn,
                      variant: AppButtonVariant.tertiary,
                      minHeight: 42,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      onPressed: cubit.clearOemFolder,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Essential 3: Permissions & Background Battery ──────────────────
        AppSurfaceCard(
          onTap: () => showSetupHealthSheet(context),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: permsAndBatteryPending == 0
                      ? AppColors.studioEmeraldContainer
                      : AppColors.warmAmberContainer,
                ),
                child: Icon(
                  permsAndBatteryPending == 0
                      ? Icons.verified_user_rounded
                      : Icons.battery_alert_rounded,
                  size: 20,
                  color: permsAndBatteryPending == 0
                      ? AppColors.studioEmerald
                      : AppColors.warmAmber,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(strings.permissionsBatteryTitle, style: typo.titleMd),
                    const SizedBox(height: 2),
                    Text(
                      strings.permissionsBatterySubtitle(
                        permsAndBatteryPending,
                      ),
                      style: typo.bodySm,
                    ),
                  ],
                ),
              ),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Essential 4: Daily Preferences ─────────────────────────────────
        AppSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(strings.sectionDailyPrefs, style: typo.titleMd),
              const SizedBox(height: 12),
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
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Collapsible Advanced Settings (collapsed by default) ───────────
        AppSurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () =>
                    setState(() => _advancedExpanded = !_advancedExpanded),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.advancedSettingsTitle,
                              style: typo.titleMd,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              strings.advancedSettingsSubtitle,
                              style: typo.bodySm,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: _advancedExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 180),
                        child: const Icon(
                          Icons.expand_more_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox.shrink(),
                secondChild: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(color: AppColors.outlineSubtle, height: 1),
                      const SizedBox(height: 14),

                      // Device info
                      Row(
                        children: [
                          const Icon(
                            Icons.smartphone_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${diag.brand} ${diag.model} • ${strings.deviceMeta(diag.androidRelease, diag.sdkInt, settings.recordingStrategy)}',
                              style: typo.monoSm,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Prefer HD Two-Way toggle & Stop button
                      if (isWirelessReady) ...[
                        _SwitchRow(
                          label: strings.wirelessToggleTitle,
                          value: settings.useWirelessEngine,
                          typo: typo,
                          onChanged: (v) => cubit.updateSettings(
                            settings.copyWith(useWirelessEngine: v),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: AppTactileButton(
                            label: strings.wirelessStopBtn,
                            variant: AppButtonVariant.tertiary,
                            minHeight: 36,
                            onPressed: cubit.stopWirelessEngine,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ] else if (isWirelessSupported) ...[
                        AppTactileButton(
                          label: strings.wirelessManualCodeBtn,
                          variant: AppButtonVariant.secondary,
                          expand: true,
                          minHeight: 40,
                          onPressed: () => showManualPairingDialog(
                            context,
                            strings: strings,
                            typo: typo,
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Call Audio Helper (Accessibility Service)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.outlineSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    strings.helperTitle,
                                    style: typo.labelLg,
                                  ),
                                ),
                                AppPillBadge(
                                  label: diag.isAccessibilityEnabled
                                      ? strings.activeBadge
                                      : (isHelperOptional
                                          ? strings.optionalBadge
                                          : strings.requiredBadge),
                                  backgroundColor: diag.isAccessibilityEnabled
                                      ? AppColors.studioEmeraldContainer
                                      : AppColors.surfaceSecondary,
                                  foregroundColor: diag.isAccessibilityEnabled
                                      ? AppColors.onStudioEmeraldContainer
                                      : AppColors.textSecondary,
                                  borderColor: diag.isAccessibilityEnabled
                                      ? AppColors.studioEmerald
                                          .withValues(alpha: 0.35)
                                      : AppColors.outline,
                                  textStyle: typo.labelSm,
                                ),
                              ],
                            ),
                            if (!diag.isAccessibilityEnabled) ...[
                              const SizedBox(height: 8),
                              if (diag.needsRestrictedSettingsGuide) ...[
                                Text(strings.restrictedStep1,
                                    style: typo.bodySm),
                                const SizedBox(height: 3),
                                Text(strings.restrictedStep2,
                                    style: typo.bodySm),
                              ] else
                                Text(strings.helperNormalGuide,
                                    style: typo.bodySm),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  if (diag.needsRestrictedSettingsGuide) ...[
                                    Expanded(
                                      child: AppTactileButton(
                                        label: strings.appInfoBtn,
                                        variant: AppButtonVariant.secondary,
                                        minHeight: 38,
                                        expand: true,
                                        onPressed: cubit.openAppInfoSettings,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: AppTactileButton(
                                      label: strings.enableBtn,
                                      variant: AppButtonVariant.secondary,
                                      minHeight: 38,
                                      expand: true,
                                      onPressed:
                                          cubit.openAccessibilitySettings,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Recording Strategy
                      Text(
                        strings.recordingStrategyLabel,
                        style: typo.labelMd.copyWith(
                          color: AppColors.textSecondary,
                        ),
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
                      const SizedBox(height: 14),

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
                        child:
                            Divider(color: AppColors.outlineSubtle, height: 1),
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
                        child:
                            Divider(color: AppColors.outlineSubtle, height: 1),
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
                      const SizedBox(height: 12),

                      // Bluetooth note
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: (isWirelessReady
                                  ? AppColors.studioEmeraldContainer
                                  : AppColors.warmAmberContainer)
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isWirelessReady
                                    ? AppColors.studioEmerald
                                    : AppColors.warmAmber)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isWirelessReady
                                  ? Icons.bluetooth_connected_rounded
                                  : Icons.bluetooth_disabled_rounded,
                              size: 18,
                              color: isWirelessReady
                                  ? AppColors.studioEmerald
                                  : AppColors.warmAmber,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isWirelessReady
                                    ? strings.wirelessBluetoothActiveNote
                                    : strings.nonRootBluetoothNote,
                                style: typo.bodySm.copyWith(
                                  color: isWirelessReady
                                      ? AppColors.onStudioEmeraldContainer
                                      : AppColors.onWarmAmberContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                crossFadeState: _advancedExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                duration: const Duration(milliseconds: 220),
              ),
            ],
          ),
        ),
      ],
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
        SizedBox(
          width: 170,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 6, 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceSecondary,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.outline),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isDense: true,
                isExpanded: true,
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
                          maxLines: 1,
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
