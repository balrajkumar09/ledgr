import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';
import 'ledgr_glass.dart';

/// Tactile spring-scale wrapper with optional haptic tick (CRED/Slice feel).
class BouncyTap extends StatefulWidget {
  const BouncyTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleFactor = 0.96,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleFactor;
  final bool haptic;

  @override
  State<BouncyTap> createState() => _BouncyTapState();
}

class _BouncyTapState extends State<BouncyTap> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 220),
    lowerBound: 0,
    upperBound: 1,
  );

  void _down(TapDownDetails _) => _ctrl.forward();
  void _up(TapUpDetails _) => _ctrl.reverse();
  void _cancel() => _ctrl.reverse();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null || widget.onLongPress != null ? _down : null,
      onTapUp: widget.onTap != null || widget.onLongPress != null ? _up : null,
      onTapCancel: widget.onTap != null || widget.onLongPress != null ? _cancel : null,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final scale = 1.0 - (1.0 - widget.scaleFactor) * _ctrl.value;
          return Transform.scale(scale: scale, child: child);
        },
        child: widget.child,
      ),
    );
  }
}

/// Smooth rolling counter for balances, totals, and net worth.
class AnimatedMoneyText extends StatelessWidget {
  const AnimatedMoneyText({
    super.key,
    required this.value,
    required this.formatter,
    required this.style,
    this.duration = const Duration(milliseconds: 480),
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final double value;
  final String Function(double) formatter;
  final TextStyle style;
  final Duration duration;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        return Text(
          formatter(v),
          style: style,
          maxLines: maxLines,
          overflow: overflow,
        );
      },
    );
  }
}

/// Staggered slide + fade entry for cards and list rows.
class StaggerReveal extends StatelessWidget {
  const StaggerReveal({
    super.key,
    required this.index,
    required this.child,
    this.offsetY = 14,
  });

  final int index;
  final Widget child;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final delayMs = (index.clamp(0, 8) * 35);
    final totalMs = 260 + delayMs;
    return TweenAnimationBuilder<double>(
      key: ValueKey(index),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        final adjusted = ((t * totalMs) - delayMs).clamp(0, 260) / 260;
        final curved = Curves.easeOutCubic.transform(adjusted);
        return Opacity(
          opacity: curved,
          child: Transform.translate(
            offset: Offset(0, offsetY * (1 - curved)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Animated sliding pill segmented control (Slice/CRED signature interaction).
/// Automatically upgrades to iOS 27 [GlassSegmentedControl] with lifted crystal
/// pill & drag-to-scrub when Liquid Glass is enabled.
class SlidingSegmentedPill<T> extends StatelessWidget {
  const SlidingSegmentedPill({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.activeColor,
    this.height = 42,
    this.padding = 4,
    this.fontSize = 12.5,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;
  final Color? activeColor;
  final double height;
  final double padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final selectedIdx = values.indexOf(selected).clamp(0, values.length - 1);
    final pillColor = activeColor ?? (p.isDark ? p.surfaceElevated : p.surface);

    if (LedgrGlassScope.of(context)) {
      return GlassSegmentedControl(
        useOwnLayer: true,
        quality: GlassQuality.standard,
        height: height,
        padding: EdgeInsets.all(padding - 1 > 1 ? padding - 1 : 2),
        borderRadius: height / 2,
        selectedIndex: selectedIdx,
        indicatorColor: activeColor != null
            ? activeColor!.withValues(alpha: p.isDark ? 0.85 : 0.90)
            : (p.isDark ? const Color(0xCC2A2A3B) : const Color(0xF5FFFFFF)),
        activeSelectedColor: activeColor != null ? Colors.white : p.textPrimary,
        backgroundColor: p.isDark
            ? Colors.white.withValues(alpha: p.isOled ? 0.08 : 0.07)
            : Colors.black.withValues(alpha: 0.055),
        selectedTextStyle: TextStyle(
          color: activeColor != null ? Colors.white : p.textPrimary,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
        unselectedTextStyle: TextStyle(
          color: p.textSecondary,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.1,
        ),
        segments: [
          for (final label in labels) GlassSegment(label: label),
        ],
        onSegmentSelected: (idx) {
          if (idx >= 0 && idx < values.length && values[idx] != selected) {
            HapticFeedback.selectionClick();
            onChanged(values[idx]);
          }
        },
      );
    }

    return Container(
      height: height,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: p.isDark ? p.surface : p.surfaceElevated,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: p.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemW = constraints.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                left: selectedIdx * itemW,
                top: 0,
                bottom: 0,
                width: itemW,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular((height - padding * 2) / 2),
                    border: Border.all(
                      color: activeColor != null
                          ? activeColor!.withValues(alpha: 0.4)
                          : p.borderStrong,
                    ),
                    boxShadow: p.isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                ),
              ),
              Row(
                children: List.generate(values.length, (i) {
                  final active = i == selectedIdx;
                  final textColor = active
                      ? (activeColor != null ? Colors.white : p.textPrimary)
                      : p.textSecondary;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!active) {
                          HapticFeedback.selectionClick();
                          onChanged(values[i]);
                        }
                      },
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 180),
                          style: TextStyle(
                            color: textColor,
                            fontSize: fontSize,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                            letterSpacing: 0.1,
                          ),
                          child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Subtle beveled surface card with optional hairline highlight.
class LedgrCard extends StatelessWidget {
  const LedgrCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.color,
    this.borderColor,
    this.onTap,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.border, width: 1),
        boxShadow: p.isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF101223).withValues(alpha: 0.045),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return BouncyTap(onTap: onTap, scaleFactor: 0.982, child: box);
  }
}
