import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/device_setup_guide.dart';
import '../../../../core/widgets/surface_components.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';
import 'manual_pairing_dialog.dart';

Future<void> showWirelessSetupSheet(BuildContext context) {
  final cubit = context.read<CallRecorderCubit>();
  final localeCubit = context.read<AppLocaleCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.canvas.withValues(alpha: 0.72),
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: cubit),
        BlocProvider.value(value: localeCubit),
      ],
      child: const _WirelessSetupSheet(),
    ),
  );
}

class _WirelessSetupSheet extends StatefulWidget {
  const _WirelessSetupSheet();

  @override
  State<_WirelessSetupSheet> createState() => _WirelessSetupSheetState();
}

class _WirelessSetupSheetState extends State<_WirelessSetupSheet> {
  RecorderBanner? _inlineBanner;

  String _localizeBanner(RecorderBanner banner, AppStrings strings) {
    return switch (banner) {
      WifiRequiredBanner() => strings.wifiRequiredBanner,
      DeveloperOptionsRequiredBanner() =>
        strings.developerOptionsRequiredBanner,
      WirelessDebuggingNeededBanner() => strings.wirelessDebuggingNeededBanner,
      NotificationPermissionRequiredBanner() =>
        strings.notificationPermissionRequiredBanner,
      WirelessInvalidInputBanner() => strings.wirelessInvalidInputBanner,
      ErrorMessageBanner(:final message) => message,
      UnexpectedErrorBanner() => strings.genericErrorBanner,
      _ => banner.defaultMessage,
    };
  }

  void _clearInlineBanner() {
    if (_inlineBanner != null) {
      setState(() => _inlineBanner = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppLocaleCubit, AppLocaleState>(
      builder: (context, localeState) {
        final strings = AppStrings.of(localeState.isArabic);
        final typo = AppTypography.forLanguage(localeState.isArabic);

        return BlocConsumer<CallRecorderCubit, CallRecorderState>(
          listenWhen: (prev, curr) {
            if (curr is! CallRecorderReady) return false;
            final prevBanner = prev is CallRecorderReady ? prev.banner : null;
            final becameReady = curr.diagnostics.isWirelessEngineReady &&
                !(prev is CallRecorderReady &&
                    prev.diagnostics.isWirelessEngineReady);
            return becameReady ||
                (curr.banner != null && curr.banner != prevBanner);
          },
          listener: (context, state) {
            if (state is! CallRecorderReady) return;
            if (state.diagnostics.isWirelessEngineReady) {
              _clearInlineBanner();
              return;
            }
            final b = state.banner;
            if (b is WifiRequiredBanner ||
                b is DeveloperOptionsRequiredBanner ||
                b is WirelessDebuggingNeededBanner ||
                b is NotificationPermissionRequiredBanner ||
                b is WirelessInvalidInputBanner ||
                b is ErrorMessageBanner ||
                b is UnexpectedErrorBanner) {
              setState(() => _inlineBanner = b);
            }
          },
          builder: (context, state) {
            if (state is! CallRecorderReady) {
              return const SizedBox.shrink();
            }

            final diag = state.diagnostics;
            final cubit = context.read<CallRecorderCubit>();
            final brand = detectDeviceBrandFamily(
              manufacturer: diag.manufacturer,
              brand: diag.brand,
            );
            final maxHeight = MediaQuery.of(context).size.height * 0.88;

            return Container(
              constraints: BoxConstraints(maxHeight: maxHeight),
              decoration: const BoxDecoration(
                color: AppColors.surfaceModal,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(
                  top: BorderSide(color: AppColors.outline),
                  left: BorderSide(color: AppColors.outline),
                  right: BorderSide(color: AppColors.outline),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outline,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.wirelessSheetTitle,
                                  style: typo.headlineMd,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  strings.wirelessSheetSubtitle,
                                  style: typo.bodySm,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppCircleIconButton(
                            icon: Icons.close_rounded,
                            tooltip: strings.close,
                            size: 36,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_inlineBanner != null &&
                                !diag.isWirelessEngineReady) ...[
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  12,
                                  10,
                                  6,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.signalCrimsonContainer
                                      .withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.signalCrimson
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      size: 18,
                                      color: AppColors.signalCrimson,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _localizeBanner(
                                          _inlineBanner!,
                                          strings,
                                        ),
                                        style: typo.bodySm.copyWith(
                                          color: AppColors
                                              .onSignalCrimsonContainer,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: strings.close,
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 30,
                                        minHeight: 30,
                                      ),
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color:
                                            AppColors.onSignalCrimsonContainer,
                                      ),
                                      onPressed: _clearInlineBanner,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            _buildBody(
                              context,
                              state: state,
                              cubit: cubit,
                              strings: strings,
                              typo: typo,
                              brand: brand,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required CallRecorderReady state,
    required CallRecorderCubit cubit,
    required AppStrings strings,
    required AppTypography typo,
    required DeviceBrandFamily brand,
  }) {
    final diag = state.diagnostics;

    // Gate 4: Active celebration!
    if (diag.isWirelessEngineReady) {
      return AppSurfaceCard(
        borderColor: AppColors.studioEmerald.withValues(alpha: 0.45),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.studioEmeraldContainer,
                border: Border.all(
                  color: AppColors.studioEmerald.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 30,
                color: AppColors.studioEmerald,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              strings.wirelessActiveTitle,
              style: typo.headlineMd,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              strings.wirelessActiveBody,
              style: typo.bodyMd,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            AppTactileButton(
              label: strings.done,
              variant: AppButtonVariant.primary,
              expand: true,
              minHeight: 48,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
    }

    if (!diag.isWirelessEngineSupported) {
      return AppSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.wirelessAndroid11Badge, style: typo.titleMd),
            const SizedBox(height: 8),
            Text(strings.wirelessUnsupportedGuide, style: typo.bodyMd),
            const SizedBox(height: 16),
            AppTactileButton(
              label: strings.done,
              variant: AppButtonVariant.secondary,
              expand: true,
              minHeight: 44,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );
    }

    // Gate 3c: Paired but stopped (post-reboot quick resume)
    if (diag.isWirelessPaired && !diag.isWirelessPairingActive) {
      return Column(
        children: [
          _WifiGateCard(
            isConnected: diag.isWifiConnected,
            strings: strings,
            typo: typo,
            onOpenWifi: () {
              _clearInlineBanner();
              cubit.openWifiSettings();
            },
          ),
          const SizedBox(height: 12),
          AppSurfaceCard(
            borderColor: AppColors.warmAmber.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.refresh_rounded,
                      size: 20,
                      color: AppColors.warmAmber,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.wirelessResumeTitle,
                        style: typo.titleMd,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _StepBox(text: strings.wirelessResumeSteps, typo: typo),
                const SizedBox(height: 14),
                AppTactileButton(
                  label: strings.wirelessOpenDebuggingBtn,
                  variant: AppButtonVariant.primary,
                  expand: true,
                  minHeight: 48,
                  onPressed: () {
                    _clearInlineBanner();
                    cubit.prepareWirelessReactivation();
                  },
                ),
                const SizedBox(height: 8),
                AppTactileButton(
                  label: strings.wirelessStartNowBtn,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  minHeight: 44,
                  isLoading: state.isStartingWirelessEngine,
                  onPressed: state.isStartingWirelessEngine
                      ? null
                      : () {
                          _clearInlineBanner();
                          cubit.startWirelessEngine(
                            restoreArmAfterReboot: diag.wasArmedBeforeReboot,
                          );
                        },
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.center,
                  child: AppTactileButton(
                    label: strings.wirelessRepairBtn,
                    variant: AppButtonVariant.tertiary,
                    minHeight: 36,
                    onPressed: () {
                      _clearInlineBanner();
                      cubit.startWirelessPairing();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // Gate 1 + Gate 2 + Gate 3a/3b (first-time setup matching Stitch design)
    final devUnlocked = diag.isDeveloperOptionsEnabled;
    final wifiOk = diag.isWifiConnected;
    final devStepIsPrimary = wifiOk && !devUnlocked;
    final pairStepIsPrimary = wifiOk && devUnlocked;

    return Column(
      children: [
        _WifiGateCard(
          isConnected: wifiOk,
          strings: strings,
          typo: typo,
          onOpenWifi: () {
            _clearInlineBanner();
            cubit.openWifiSettings();
          },
        ),
        const SizedBox(height: 12),

        // Gate 2: Unlock Developer Options
        AppSurfaceCard(
          borderColor: !devUnlocked
              ? AppColors.warmAmber.withValues(alpha: 0.45)
              : AppColors.studioEmerald.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    devUnlocked
                        ? Icons.check_circle_rounded
                        : Icons.tune_rounded,
                    size: 20,
                    color: devUnlocked
                        ? AppColors.studioEmerald
                        : AppColors.warmAmber,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.wirelessUnlockDevTitle,
                      style: typo.titleMd,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppPillBadge(
                    label: devUnlocked
                        ? strings.wirelessReadyPill
                        : strings.wirelessStepBadge2,
                    backgroundColor: devUnlocked
                        ? AppColors.studioEmeraldContainer
                        : AppColors.warmAmberContainer,
                    foregroundColor: devUnlocked
                        ? AppColors.onStudioEmeraldContainer
                        : AppColors.onWarmAmberContainer,
                    borderColor: (devUnlocked
                            ? AppColors.studioEmerald
                            : AppColors.warmAmber)
                        .withValues(alpha: 0.32),
                    textStyle: typo.labelSm,
                  ),
                ],
              ),
              if (!devUnlocked) ...[
                const SizedBox(height: 12),
                _StepBox(
                  text: strings.developerOptionsGuide(brand),
                  typo: typo,
                ),
                const SizedBox(height: 12),
                AppTactileButton(
                  label: strings.wirelessOpenAboutPhoneBtn,
                  variant: devStepIsPrimary
                      ? AppButtonVariant.primary
                      : AppButtonVariant.secondary,
                  expand: true,
                  minHeight: 46,
                  onPressed: () {
                    _clearInlineBanner();
                    cubit.openAboutPhoneSettings();
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Gate 3: Pair & Start
        AppSurfaceCard(
          borderColor: diag.isWirelessPairingActive || pairStepIsPrimary
              ? AppColors.signalCrimson.withValues(alpha: 0.4)
              : AppColors.outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.link_rounded,
                    size: 20,
                    color: diag.isWirelessPairingActive
                        ? AppColors.signalCrimson
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      strings.wirelessPairAndStartTitle,
                      style: typo.titleMd,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppPillBadge(
                    label: diag.isWirelessPairingActive
                        ? strings.wirelessPairingBadge
                        : strings.wirelessStepBadge3,
                    backgroundColor: diag.isWirelessPairingActive
                        ? AppColors.signalCrimsonContainer
                        : AppColors.surfaceSecondary,
                    foregroundColor: diag.isWirelessPairingActive
                        ? AppColors.onSignalCrimsonContainer
                        : AppColors.textSecondary,
                    borderColor: diag.isWirelessPairingActive
                        ? AppColors.signalCrimson.withValues(alpha: 0.35)
                        : AppColors.outline,
                    textStyle: typo.labelSm,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _StepBox(text: strings.wirelessPairSteps, typo: typo),
              const SizedBox(height: 14),
              if (diag.isWirelessPairingActive) ...[
                Row(
                  children: [
                    Expanded(
                      child: AppTactileButton(
                        label: strings.wirelessDevOptionsBtn,
                        variant: AppButtonVariant.primary,
                        expand: true,
                        minHeight: 46,
                        onPressed: () {
                          _clearInlineBanner();
                          cubit.openDeveloperOptions();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppTactileButton(
                      label: strings.cancel,
                      variant: AppButtonVariant.secondary,
                      minHeight: 46,
                      onPressed: () {
                        _clearInlineBanner();
                        cubit.stopWirelessPairing();
                      },
                    ),
                  ],
                ),
              ] else ...[
                AppTactileButton(
                  label: strings.wirelessOpenDevAndPairBtn,
                  variant: pairStepIsPrimary
                      ? AppButtonVariant.primary
                      : AppButtonVariant.secondary,
                  expand: true,
                  minHeight: 48,
                  onPressed: () {
                    _clearInlineBanner();
                    cubit.startWirelessPairing();
                  },
                ),
              ],
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => showManualPairingDialog(
                    context,
                    strings: strings,
                    typo: typo,
                  ),
                  child: Text(
                    strings.wirelessEnterManualLink,
                    style: typo.labelMd.copyWith(
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WifiGateCard extends StatelessWidget {
  const _WifiGateCard({
    required this.isConnected,
    required this.strings,
    required this.typo,
    required this.onOpenWifi,
  });

  final bool isConnected;
  final AppStrings strings;
  final AppTypography typo;
  final VoidCallback onOpenWifi;

  @override
  Widget build(BuildContext context) {
    final accent = isConnected ? AppColors.studioEmerald : AppColors.warmAmber;
    final bg = isConnected
        ? AppColors.studioEmeraldContainer
        : AppColors.warmAmberContainer;
    final fg = isConnected
        ? AppColors.onStudioEmeraldContainer
        : AppColors.onWarmAmberContainer;

    return AppSurfaceCard(
      borderColor: accent.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isConnected
                    ? Icons.check_circle_rounded
                    : Icons.wifi_off_rounded,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(strings.wirelessGateWifiTitle, style: typo.titleMd),
                    Text(
                      isConnected
                          ? strings.wirelessGateWifiReady
                          : strings.wirelessGateWifiOff,
                      style: typo.bodySm,
                    ),
                  ],
                ),
              ),
              if (isConnected) ...[
                const SizedBox(width: 8),
                AppPillBadge(
                  label: strings.wirelessReadyPill,
                  backgroundColor: bg,
                  foregroundColor: fg,
                  borderColor: accent.withValues(alpha: 0.35),
                  textStyle: typo.labelSm,
                ),
              ],
            ],
          ),
          if (!isConnected) ...[
            const SizedBox(height: 12),
            AppTactileButton(
              label: strings.wirelessOpenWifiBtn,
              variant: AppButtonVariant.amberOutline,
              expand: true,
              minHeight: 44,
              onPressed: onOpenWifi,
            ),
          ],
        ],
      ),
    );
  }
}

class _StepBox extends StatelessWidget {
  const _StepBox({required this.text, required this.typo});

  final String text;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outlineSubtle),
      ),
      child: Text(
        text,
        style: typo.bodySm.copyWith(color: AppColors.textPrimary, height: 1.55),
      ),
    );
  }
}
