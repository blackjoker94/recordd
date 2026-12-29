import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/preferences/app_preferences_repo.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/device_setup_guide.dart';
import '../../../../core/widgets/recordd_logo.dart';
import '../../../../core/widgets/surface_components.dart';
import '../../domain/entity/recorder_settings.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';
import '../widgets/wireless_setup_sheet.dart';

enum _RecordingModeChoice { oem, hd, basic }

class OnboardingWizardScreen extends StatefulWidget {
  const OnboardingWizardScreen({super.key});

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  static const int _totalSteps = 4;
  int _step = 1;
  _RecordingModeChoice _selectedMode = _RecordingModeChoice.hd;
  bool _initializedMode = false;
  bool _dontAskConsent = true;

  void _initRecommendedMode(CallRecorderReady state) {
    if (_initializedMode) return;
    _initializedMode = true;
    final diag = state.diagnostics;
    final brand = detectDeviceBrandFamily(
      manufacturer: diag.manufacturer,
      brand: diag.brand,
    );
    if (diag.hasOemFolderLinked || hasLikelyBuiltInDialerRecorder(brand)) {
      _selectedMode = _RecordingModeChoice.oem;
    } else if (diag.isWirelessEngineSupported) {
      _selectedMode = _RecordingModeChoice.hd;
    } else {
      _selectedMode = _RecordingModeChoice.basic;
    }
  }

  void _nextStep() {
    if (_step < _totalSteps) {
      setState(() => _step++);
    }
  }

  void _prevStep() {
    if (_step > 1) {
      setState(() => _step--);
    }
  }

  Future<void> _handleModeContinue(
    BuildContext context,
    CallRecorderCubit cubit,
    CallRecorderReady state,
  ) async {
    switch (_selectedMode) {
      case _RecordingModeChoice.oem:
        if (!state.diagnostics.hasOemFolderLinked) {
          await cubit.pickOemFolder();
        }
        if (!mounted) return;
        final latest = cubit.state;
        if (latest is! CallRecorderReady ||
            !latest.diagnostics.hasOemFolderLinked) {
          return;
        }
        await cubit.updateSettings(
          latest.settings.copyWith(recordingStrategy: RecordingStrategy.oemOnly),
        );
        if (mounted) _nextStep();
      case _RecordingModeChoice.hd:
        await cubit.updateSettings(
          state.settings.copyWith(
            useWirelessEngine: true,
            recordingStrategy:
                state.settings.recordingStrategy == RecordingStrategy.oemOnly
                    ? RecordingStrategy.hybrid
                    : state.settings.recordingStrategy,
          ),
        );
        if (!mounted || !context.mounted) return;
        if (!state.diagnostics.isWirelessEngineReady &&
            state.diagnostics.isWirelessEngineSupported) {
          await showWirelessSetupSheet(context);
        }
        if (!mounted) return;
        final latest = cubit.state;
        if (latest is CallRecorderReady &&
            latest.diagnostics.isWirelessEngineReady) {
          _nextStep();
        }
      case _RecordingModeChoice.basic:
        if (state.settings.recordingStrategy == RecordingStrategy.oemOnly &&
            !state.diagnostics.hasOemFolderLinked) {
          await cubit.updateSettings(
            state.settings.copyWith(
              recordingStrategy: RecordingStrategy.hybrid,
              speakerFallbackMode: SpeakerFallbackMode.whenSilenced,
            ),
          );
        }
        if (mounted) _nextStep();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppLocaleCubit, AppLocaleState>(
      builder: (context, localeState) {
        final strings = AppStrings.of(localeState.isArabic);
        final typo = AppTypography.forLanguage(localeState.isArabic);
        final localeCubit = context.read<AppLocaleCubit>();

        return BlocBuilder<CallRecorderCubit, CallRecorderState>(
          builder: (context, state) {
            if (state is! CallRecorderReady) return const SizedBox.shrink();
            _initRecommendedMode(state);
            final cubit = context.read<CallRecorderCubit>();

            return Scaffold(
              backgroundColor: AppColors.canvas,
              body: SafeArea(
                child: Column(
                  children: [
                    // ── Top Progress Bar & Skip ─────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              if (_step > 1)
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: _prevStep,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      strings.backTooltip,
                                      style: typo.labelMd.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  strings.onboardingStepLabel(
                                    _step,
                                    _totalSteps,
                                  ),
                                  style: typo.labelMd.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              if (_step > 1) ...[
                                const SizedBox(width: 10),
                                Text(
                                  strings.onboardingStepLabel(
                                    _step,
                                    _totalSteps,
                                  ),
                                  style: typo.labelMd.copyWith(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                              const Spacer(),
                              TextButton(
                                onPressed: () =>
                                    cubit.completeOnboarding(armNow: false),
                                child: Text(
                                  strings.skip,
                                  style: typo.labelMd.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: List.generate(_totalSteps, (index) {
                              final filled = index < _step;
                              return Expanded(
                                child: Container(
                                  height: 3,
                                  margin: EdgeInsetsDirectional.only(
                                    end: index == _totalSteps - 1 ? 0 : 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: filled
                                        ? AppColors.signalCrimson
                                        : AppColors.outline,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),

                    // ── Step Content ────────────────────────────────────────
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                        child: switch (_step) {
                          1 => _buildWelcomeStep(
                              localeState,
                              localeCubit,
                              strings,
                              typo,
                            ),
                          2 => _buildPermissionsStep(
                              state,
                              cubit,
                              strings,
                              typo,
                            ),
                          3 => _buildModeStep(
                              state,
                              strings,
                              typo,
                            ),
                          _ => _buildFinishStep(
                              state,
                              cubit,
                              strings,
                              typo,
                            ),
                        },
                      ),
                    ),

                    // ── Bottom Primary CTA ──────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: _buildBottomCta(
                        context,
                        state: state,
                        cubit: cubit,
                        strings: strings,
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

  Widget _buildWelcomeStep(
    AppLocaleState localeState,
    AppLocaleCubit localeCubit,
    AppStrings strings,
    AppTypography typo,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 32),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: AppColors.signalCrimsonContainer,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.signalCrimson.withValues(alpha: 0.4),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.signalCrimson.withValues(alpha: 0.25),
                blurRadius: 36,
              ),
            ],
          ),
          child: const Center(
            child: RecorddLogoMark(
              size: 46,
              showOuterArcs: false,
              showCapsuleFill: false,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          strings.onboardingWelcomeTitle,
          style: typo.headlineLg,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          strings.onboardingWelcomeBody,
          style: typo.bodyMd,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 36),
        AppSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(
                Icons.translate_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 10),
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
      ],
    );
  }

  Widget _buildPermissionsStep(
    CallRecorderReady state,
    CallRecorderCubit cubit,
    AppStrings strings,
    AppTypography typo,
  ) {
    final diag = state.diagnostics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(strings.onboardingPermsTitle, style: typo.headlineLg),
        const SizedBox(height: 8),
        Text(strings.onboardingPermsBody, style: typo.bodyMd),
        const SizedBox(height: 22),
        _PermissionInfoCard(
          icon: Icons.call_rounded,
          title: strings.onboardingPermPhoneTitle,
          description: strings.onboardingPermPhoneDesc,
          granted: diag.hasCorePermissions,
          typo: typo,
        ),
        const SizedBox(height: 12),
        _PermissionInfoCard(
          icon: Icons.notifications_none_rounded,
          title: strings.onboardingPermNotifTitle,
          description: strings.onboardingPermNotifDesc,
          granted: diag.hasNotificationPermission,
          typo: typo,
        ),
        const SizedBox(height: 12),
        _PermissionInfoCard(
          icon: Icons.contacts_outlined,
          title: strings.onboardingPermContactsTitle,
          description: strings.onboardingPermContactsDesc,
          granted: diag.hasCallLogPermission && diag.hasContactsPermission,
          typo: typo,
        ),
        if (diag.hasCorePermissions && diag.hasNotificationPermission) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.studioEmerald,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                strings.onboardingPermsGranted,
                style: typo.labelLg.copyWith(color: AppColors.studioEmerald),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildModeStep(
    CallRecorderReady state,
    AppStrings strings,
    AppTypography typo,
  ) {
    final diag = state.diagnostics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(strings.onboardingModeTitle, style: typo.headlineLg),
        const SizedBox(height: 8),
        Text(strings.onboardingModeSubtitle, style: typo.bodyMd),
        const SizedBox(height: 22),
        _ModeOptionCard(
          icon: Icons.folder_special_rounded,
          iconColor: AppColors.studioEmerald,
          iconBg: AppColors.studioEmeraldContainer,
          title: strings.modeOemTitle,
          badgeLabel: strings.modeOemBadge,
          badgeColor: AppColors.studioEmerald,
          badgeBg: AppColors.studioEmeraldContainer,
          badgeFg: AppColors.onStudioEmeraldContainer,
          description: strings.modeOemDesc,
          selected: _selectedMode == _RecordingModeChoice.oem,
          typo: typo,
          onTap: () => setState(() => _selectedMode = _RecordingModeChoice.oem),
        ),
        if (diag.isWirelessEngineSupported) ...[
          const SizedBox(height: 12),
          _ModeOptionCard(
            icon: Icons.graphic_eq_rounded,
            iconColor: AppColors.signalCrimson,
            iconBg: AppColors.signalCrimsonContainer,
            title: strings.modeHdTitle,
            badgeLabel: strings.modeHdBadge,
            badgeColor: AppColors.signalCrimson,
            badgeBg: AppColors.signalCrimsonContainer,
            badgeFg: AppColors.onSignalCrimsonContainer,
            description: strings.modeHdDesc,
            selected: _selectedMode == _RecordingModeChoice.hd,
            typo: typo,
            onTap: () =>
                setState(() => _selectedMode = _RecordingModeChoice.hd),
          ),
        ],
        const SizedBox(height: 12),
        _ModeOptionCard(
          icon: Icons.bolt_rounded,
          iconColor: AppColors.textSecondary,
          iconBg: AppColors.surfaceSecondary,
          title: strings.modeBasicTitle,
          description: strings.modeBasicDesc,
          selected: _selectedMode == _RecordingModeChoice.basic,
          typo: typo,
          onTap: () =>
              setState(() => _selectedMode = _RecordingModeChoice.basic),
        ),
      ],
    );
  }

  Widget _buildFinishStep(
    CallRecorderReady state,
    CallRecorderCubit cubit,
    AppStrings strings,
    AppTypography typo,
  ) {
    final batteryOk = state.diagnostics.isBatteryOptimizationIgnored;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(strings.onboardingFinishTitle, style: typo.headlineLg),
        const SizedBox(height: 8),
        Text(strings.onboardingFinishBody, style: typo.bodyMd),
        const SizedBox(height: 22),
        AppSurfaceCard(
          borderColor: batteryOk
              ? AppColors.studioEmerald.withValues(alpha: 0.4)
              : AppColors.warmAmber.withValues(alpha: 0.45),
          child: Row(
            children: [
              Icon(
                batteryOk
                    ? Icons.check_circle_rounded
                    : Icons.battery_alert_rounded,
                color:
                    batteryOk ? AppColors.studioEmerald : AppColors.warmAmber,
                size: 24,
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
              if (batteryOk)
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
                  minHeight: 38,
                  onPressed: cubit.requestIgnoreBatteryOptimizations,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.warmAmberContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.warmAmber.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.gavel_rounded,
                  size: 18,
                  color: AppColors.warmAmber,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.consentLegalNote,
                  style: typo.bodySm.copyWith(
                    color: AppColors.onWarmAmberContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppSurfaceCard(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  strings.onboardingDontAskConsent,
                  style: typo.bodyMd.copyWith(color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(width: 12),
              AppToggleSwitch(
                value: _dontAskConsent,
                semanticLabel: strings.onboardingDontAskConsent,
                onChanged: (v) => setState(() => _dontAskConsent = v),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomCta(
    BuildContext context, {
    required CallRecorderReady state,
    required CallRecorderCubit cubit,
    required AppStrings strings,
  }) {
    switch (_step) {
      case 1:
        return AppTactileButton(
          label: strings.onboardingGetStarted,
          variant: AppButtonVariant.primary,
          expand: true,
          minHeight: 52,
          onPressed: _nextStep,
        );
      case 2:
        final ready = state.diagnostics.hasCorePermissions;
        return AppTactileButton(
          label: ready ? strings.continueAction : strings.onboardingAllowPermsBtn,
          variant: AppButtonVariant.primary,
          expand: true,
          minHeight: 52,
          onPressed: () async {
            if (ready) {
              _nextStep();
            } else {
              await cubit.requestPermissions();
              if (!mounted) return;
              final latest = cubit.state;
              if (latest is CallRecorderReady &&
                  latest.diagnostics.hasCorePermissions) {
                _nextStep();
              }
            }
          },
        );
      case 3:
        return AppTactileButton(
          label: strings.continueAction,
          variant: AppButtonVariant.primary,
          expand: true,
          minHeight: 52,
          onPressed: () => _handleModeContinue(context, cubit, state),
        );
      default:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTactileButton(
              label: strings.onboardingFinishBtn,
              variant: AppButtonVariant.primary,
              expand: true,
              minHeight: 52,
              onPressed: () => cubit.completeOnboarding(
                armNow: true,
                rememberConsent: _dontAskConsent,
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => cubit.completeOnboarding(
                armNow: false,
                rememberConsent: _dontAskConsent,
              ),
              child: Text(strings.onboardingFinishLater),
            ),
          ],
        );
    }
  }
}

class _PermissionInfoCard extends StatelessWidget {
  const _PermissionInfoCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.typo,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      borderColor: granted
          ? AppColors.studioEmerald.withValues(alpha: 0.35)
          : AppColors.outline,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: granted
                  ? AppColors.studioEmeraldContainer
                  : AppColors.surfaceSecondary,
            ),
            child: Icon(
              granted ? Icons.check_rounded : icon,
              size: 20,
              color:
                  granted ? AppColors.studioEmerald : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: typo.titleMd),
                const SizedBox(height: 2),
                Text(description, style: typo.bodySm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  const _ModeOptionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.description,
    required this.selected,
    required this.typo,
    required this.onTap,
    this.badgeLabel,
    this.badgeColor,
    this.badgeBg,
    this.badgeFg,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String description;
  final bool selected;
  final AppTypography typo;
  final VoidCallback onTap;
  final String? badgeLabel;
  final Color? badgeColor;
  final Color? badgeBg;
  final Color? badgeFg;

  @override
  Widget build(BuildContext context) {
    return AppSurfaceCard(
      onTap: onTap,
      borderRadius: 18,
      borderColor: selected ? AppColors.signalCrimson : AppColors.outline,
      boxShadow: selected
          ? [
              BoxShadow(
                color: AppColors.signalCrimson.withValues(alpha: 0.14),
                blurRadius: 20,
              ),
            ]
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: typo.titleMd),
                if (badgeLabel != null) ...[
                  const SizedBox(height: 6),
                  AppPillBadge(
                    label: badgeLabel!,
                    backgroundColor: badgeBg ?? AppColors.surfaceSecondary,
                    foregroundColor: badgeFg ?? AppColors.textPrimary,
                    borderColor:
                        (badgeColor ?? AppColors.outline).withValues(alpha: 0.35),
                    textStyle: typo.labelSm,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(description, style: typo.bodySm),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AppColors.signalCrimson : AppColors.outline,
                width: selected ? 2 : 1.5,
              ),
            ),
            child: selected
                ? Center(
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.signalCrimson,
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
