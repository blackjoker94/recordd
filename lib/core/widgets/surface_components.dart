import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 40×40 circular matte icon button with optional amber pending badge dot.
class AppCircleIconButton extends StatelessWidget {
  const AppCircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.showAmberBadge = false,
    this.iconColor = AppColors.textPrimary,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool showAmberBadge;
  final Color iconColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: AppColors.surface,
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.outline),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Icon(icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );

    final wrapped = showAmberBadge
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              button,
              PositionedDirectional(
                top: 2,
                end: 2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppColors.warmAmber,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 1.5),
                  ),
                ),
              ),
            ],
          )
        : button;

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: wrapped);
    }
    return wrapped;
  }
}

/// Semantic pill badge with optional leading dot or icon.
class AppPillBadge extends StatelessWidget {
  const AppPillBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    this.icon,
    this.dotColor,
    this.textStyle,
    this.forceLtr = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final IconData? icon;
  final Color? dotColor;
  final TextStyle? textStyle;
  final bool forceLtr;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dotColor != null) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
        ] else if (icon != null) ...[
          Icon(icon, size: 14, color: foregroundColor),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (textStyle ??
                    Theme.of(context).textTheme.labelSmall ??
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))
                .copyWith(color: foregroundColor),
          ),
        ),
      ],
    );

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: forceLtr
          ? Directionality(textDirection: TextDirection.ltr, child: content)
          : content,
    );
  }
}

/// Matte graphite elevated card with crisp 1px hairline border.
class AppSurfaceCard extends StatelessWidget {
  const AppSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 16,
    this.backgroundColor = AppColors.surface,
    this.borderColor = AppColors.outline,
    this.boxShadow,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color backgroundColor;
  final Color borderColor;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = BoxDecoration(
      color: backgroundColor,
      borderRadius: radius,
      border: Border.all(color: borderColor),
      boxShadow: boxShadow,
    );

    if (onTap == null) {
      return Container(
        padding: padding,
        decoration: decoration,
        child: child,
      );
    }

    return DecoratedBox(
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum AppButtonVariant { primary, secondary, tertiary, amberOutline }

/// Tactile pill button with 120ms press feedback and top-edge highlight.
class AppTactileButton extends StatefulWidget {
  const AppTactileButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.minHeight = 44,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final bool expand;

  @override
  State<AppTactileButton> createState() => _AppTactileButtonState();
}

class _AppTactileButtonState extends State<AppTactileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.isLoading;

    final (Color bg, Color fg, Color border, Color? highlight) =
        switch (widget.variant) {
      AppButtonVariant.primary => (
          _pressed ? AppColors.signalCrimson : AppColors.primaryBtn,
          AppColors.onPrimaryBtn,
          AppColors.signalCrimson.withValues(alpha: 0.45),
          Colors.white.withValues(alpha: 0.2),
        ),
      AppButtonVariant.secondary => (
          _pressed ? AppColors.canvas : AppColors.surfaceSecondary,
          AppColors.textPrimary,
          AppColors.outline,
          Colors.white.withValues(alpha: 0.06),
        ),
      AppButtonVariant.tertiary => (
          _pressed ? AppColors.surfaceSecondary : Colors.transparent,
          AppColors.textSecondary,
          Colors.transparent,
          null,
        ),
      AppButtonVariant.amberOutline => (
          _pressed ? AppColors.warmAmberContainer : AppColors.surfaceSecondary,
          AppColors.warmAmber,
          AppColors.warmAmber.withValues(alpha: 0.42),
          null,
        ),
    };

    final inner = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: fg,
            ),
          ),
          const SizedBox(width: 8),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 17, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (Theme.of(context).textTheme.labelLarge ??
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))
                .copyWith(color: fg, fontSize: 13),
          ),
        ),
      ],
    );

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _pressed = false);
                widget.onPressed?.call();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            constraints: BoxConstraints(minHeight: widget.minHeight),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border),
              gradient: highlight != null
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.25],
                      colors: [
                        Color.alphaBlend(highlight.withValues(alpha: 0.14), bg),
                        bg,
                      ],
                    )
                  : null,
            ),
            child: inner,
          ),
        ),
      ),
    );
  }
}

class AppSegmentOption<T> {
  const AppSegmentOption({
    required this.value,
    required this.label,
    this.textStyle,
  });

  final T value;
  final String label;
  final TextStyle? textStyle;
}

/// Pill segmented selector matching Stitch `EngineSetup.html` & `Recordings`.
class AppSegmentedPill<T> extends StatelessWidget {
  const AppSegmentedPill({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.expand = false,
  });

  final List<AppSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final children = options.map((opt) {
      final isSelected = opt.value == selected;
      final pill = GestureDetector(
        onTap: () => onChanged(opt.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color:
                isSelected ? AppColors.surfaceSecondary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected ? AppColors.outline : Colors.transparent,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            opt.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (opt.textStyle ??
                    Theme.of(context).textTheme.labelMedium ??
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))
                .copyWith(
              color: isSelected
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      );
      return expand ? Expanded(child: pill) : pill;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.outlineSubtle),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// Custom 48×28 toggle switch matching Stitch `EngineSetup.html`.
class AppToggleSwitch extends StatelessWidget {
  const AppToggleSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: semanticLabel,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          width: 48,
          height: 28,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? AppColors.signalCrimson
                : AppColors.surfaceSecondary,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: value ? AppColors.signalCrimson : AppColors.outline,
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            alignment: value
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color:
                    value ? AppColors.onPrimaryBtn : AppColors.textSecondary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
