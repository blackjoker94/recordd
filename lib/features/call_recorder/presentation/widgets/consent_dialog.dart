import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/recordd_logo.dart';
import '../../../../core/widgets/surface_components.dart';

class ConsentDecision {
  const ConsentDecision({
    required this.confirmed,
    required this.dontAskAgain,
  });

  final bool confirmed;
  final bool dontAskAgain;
}

/// Shows the frosted matte consent modal asking the user before turning on.
Future<ConsentDecision> showConsentDialog(
  BuildContext context, {
  AppStrings? strings,
}) async {
  final resolvedStrings = strings ??
      AppStrings.of(Localizations.localeOf(context).languageCode == 'ar');
  final result = await showGeneralDialog<ConsentDecision>(
    context: context,
    barrierDismissible: false,
    barrierColor: AppColors.canvas.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: const Cubic(0.2, 0.0, 0.0, 1.0),
        reverseCurve: const Cubic(0.3, 0.0, 1.0, 1.0),
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (context, _, __) => _ConsentDialog(strings: resolvedStrings),
  );
  return result ?? const ConsentDecision(confirmed: false, dontAskAgain: false);
}

class _ConsentDialog extends StatefulWidget {
  const _ConsentDialog({required this.strings});

  final AppStrings strings;

  @override
  State<_ConsentDialog> createState() => _ConsentDialogState();
}

class _ConsentDialogState extends State<_ConsentDialog> {
  bool _dontAskAgain = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final strings = widget.strings;

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                decoration: BoxDecoration(
                  color: AppColors.surfaceModal,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.outline),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.75),
                      blurRadius: 64,
                      offset: const Offset(0, 24),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // Subtle crimson top subsurface glow
                    Positioned(
                      top: -56,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          width: 200,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.signalCrimson.withValues(alpha: 0.24),
                                AppColors.signalCrimson.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: AppColors.signalCrimsonContainer,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: AppColors.signalCrimson
                                    .withValues(alpha: 0.4),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.signalCrimson
                                      .withValues(alpha: 0.28),
                                  blurRadius: 28,
                                ),
                              ],
                            ),
                            child: const Center(
                              child: RecorddLogoMark(
                                size: 36,
                                showOuterArcs: false,
                                showCapsuleFill: false,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            strings.consentTitle,
                            style: textTheme.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            strings.consentBody,
                            style: textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),

                          // Warm amber legal compliance callout
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.warmAmberContainer
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color:
                                    AppColors.warmAmber.withValues(alpha: 0.35),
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
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.onWarmAmberContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // "Don't ask me again" checkbox row
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                setState(() => _dontAskAgain = !_dontAskAgain),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: Checkbox(
                                      value: _dontAskAgain,
                                      activeColor: AppColors.signalCrimson,
                                      side: const BorderSide(
                                        color: AppColors.outline,
                                        width: 1.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      onChanged: (v) => setState(
                                        () => _dontAskAgain = v ?? false,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      strings.consentDontAskAgain,
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Side-by-side pill actions
                          Row(
                            children: [
                              Expanded(
                                child: AppTactileButton(
                                  label: strings.consentDecline,
                                  variant: AppButtonVariant.secondary,
                                  minHeight: 48,
                                  expand: true,
                                  onPressed: () => Navigator.of(context).pop(
                                    const ConsentDecision(
                                      confirmed: false,
                                      dontAskAgain: false,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: AppTactileButton(
                                  label: strings.consentConfirm,
                                  variant: AppButtonVariant.primary,
                                  minHeight: 48,
                                  expand: true,
                                  onPressed: () => Navigator.of(context).pop(
                                    ConsentDecision(
                                      confirmed: true,
                                      dontAskAgain: _dontAskAgain,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
