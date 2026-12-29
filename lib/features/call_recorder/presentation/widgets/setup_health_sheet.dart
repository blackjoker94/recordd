import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/surface_components.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';
import 'wireless_setup_sheet.dart';

Future<void> showSetupHealthSheet(BuildContext context) {
  final cubit = context.read<CallRecorderCubit>();
  final localeCubit = context.read<AppLocaleCubit>();
  final parentContext = context;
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
      child: _SetupHealthSheet(parentContext: parentContext),
    ),
  );
}

class _SetupHealthSheet extends StatelessWidget {
  const _SetupHealthSheet({required this.parentContext});

  final BuildContext parentContext;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppLocaleCubit, AppLocaleState>(
      builder: (context, localeState) {
        final strings = AppStrings.of(localeState.isArabic);
        final typo = AppTypography.forLanguage(localeState.isArabic);

        return BlocBuilder<CallRecorderCubit, CallRecorderState>(
          builder: (context, state) {
            if (state is! CallRecorderReady) return const SizedBox.shrink();
            final diag = state.diagnostics;
            final cubit = context.read<CallRecorderCubit>();

            return Container(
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
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.healthSheetTitle,
                                  style: typo.headlineMd,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  strings.healthSheetSubtitle,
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
                      const SizedBox(height: 16),
                      _HealthRow(
                        title: strings.healthRowCore,
                        subtitle: strings.healthRowCoreDesc,
                        isOk: diag.hasCorePermissions,
                        fixLabel: strings.fixAction,
                        typo: typo,
                        onFix: cubit.requestPermissions,
                      ),
                      const SizedBox(height: 10),
                      _HealthRow(
                        title: strings.healthRowNotif,
                        subtitle: strings.healthRowNotifDesc,
                        isOk: diag.hasNotificationPermission,
                        fixLabel: strings.fixAction,
                        typo: typo,
                        onFix: cubit.requestPermissions,
                      ),
                      const SizedBox(height: 10),
                      _HealthRow(
                        title: strings.healthRowAudio,
                        subtitle: strings.healthRowAudioDesc,
                        isOk: diag.hasEffectiveRecordingMethod(state.settings),
                        fixLabel: strings.fixAction,
                        typo: typo,
                        onFix: () {
                          if (diag.isWirelessEngineReady &&
                              !state.settings.useWirelessEngine) {
                            cubit.updateSettings(
                              state.settings.copyWith(useWirelessEngine: true),
                            );
                            return;
                          }
                          Navigator.of(context).pop();
                          if (diag.isWirelessEngineSupported) {
                            if (parentContext.mounted) {
                              showWirelessSetupSheet(parentContext);
                            }
                          } else {
                            cubit.openAccessibilitySettings();
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      _HealthRow(
                        title: strings.healthRowBattery,
                        subtitle: strings.healthRowBatteryDesc,
                        isOk: diag.isBatteryOptimizationIgnored,
                        fixLabel: strings.fixAction,
                        typo: typo,
                        onFix: cubit.requestIgnoreBatteryOptimizations,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.outlineSubtle),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 18,
                              color: AppColors.studioEmerald,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                strings.healthTestTip,
                                style: typo.bodySm,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      AppTactileButton(
                        label: strings.done,
                        variant: AppButtonVariant.secondary,
                        expand: true,
                        minHeight: 46,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow({
    required this.title,
    required this.subtitle,
    required this.isOk,
    required this.fixLabel,
    required this.typo,
    required this.onFix,
  });

  final String title;
  final String subtitle;
  final bool isOk;
  final String fixLabel;
  final AppTypography typo;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final accent = isOk ? AppColors.studioEmerald : AppColors.warmAmber;
    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor:
          isOk ? AppColors.outline : AppColors.warmAmber.withValues(alpha: 0.38),
      child: Row(
        children: [
          Icon(
            isOk ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: accent,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: typo.titleMd),
                Text(subtitle, style: typo.bodySm),
              ],
            ),
          ),
          if (!isOk) ...[
            const SizedBox(width: 8),
            AppTactileButton(
              label: fixLabel,
              variant: AppButtonVariant.amberOutline,
              minHeight: 34,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              onPressed: onFix,
            ),
          ],
        ],
      ),
    );
  }
}
