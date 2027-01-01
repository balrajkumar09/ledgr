import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';
import 'ledgr_glass.dart';

/// Returns true when the OS "Remove animations" / reduced-motion setting is enabled.
bool ledgrReducedMotion(BuildContext context) {
  return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Tactile spring-scale wrapper with crisp haptic tick (CRED/Slice feel).
/// Respects system reduced-motion settings automatically.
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
    duration: const Duration(milliseconds: 105),
    reverseDuration: const Duration(milliseconds: 210),
    lowerBound: 0,
    upperBound: 1,
  );

  bool get _interactive => widget.onTap != null || widget.onLongPress != null;

  void _down(TapDownDetails _) {
    if (ledgrReducedMotion(context)) return;
    _ctrl.forward();
  }

  void _up(TapUpDetails _) {
    if (_ctrl.value > 0) _ctrl.reverse();
  }

  void _cancel() {
    if (_ctrl.value > 0) _ctrl.reverse();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = ledgrReducedMotion(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _interactive ? _down : null,
      onTapUp: _interactive ? _up : null,
      onTapCancel: _interactive ? _cancel : null,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: reduce
          ? widget.child
          : AnimatedBuilder(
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
/// Jumps straight to the final string when reduced motion is enabled.
class AnimatedMoneyText extends StatelessWidget {
  const AnimatedMoneyText({
    super.key,
    required this.value,
    required this.formatter,
    required this.style,
    this.duration = const Duration(milliseconds: 480),
    this.beginValue,
    this.animateFromZero = false,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final double value;
  final String Function(double) formatter;
  final TextStyle style;
  final Duration duration;
  final double? beginValue;
  final bool animateFromZero;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    if (ledgrReducedMotion(context)) {
      return Text(
        formatter(value),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        begin: beginValue ?? (animateFromZero ? 0 : null),
        end: value,
      ),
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

/// Subtle, GPU-isolated vertical breathing drift for editorial backdrop words.
/// Automatically holds still when reduced motion is enabled or TickerMode is off.
class EditorialBreath extends StatefulWidget {
  const EditorialBreath({
    super.key,
    required this.child,
    this.driftY = 5.0,
    this.minOpacity = 0.78,
    this.maxOpacity = 1.0,
    this.period = const Duration(seconds: 6),
  });

  final Widget child;
  final double driftY;
  final double minOpacity;
  final double maxOpacity;
  final Duration period;

  @override
  State<EditorialBreath> createState() => _EditorialBreathState();
}

class _EditorialBreathState extends State<EditorialBreath>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _curve;

  void _syncController(bool reduce) {
    if (reduce) {
      _ctrl?.stop();
      return;
    }
    final ctrl = _ctrl ??= AnimationController(
      vsync: this,
      duration: widget.period,
    );
    _curve ??= CurvedAnimation(parent: ctrl, curve: Curves.easeInOutSine);
    if (!ctrl.isAnimating) {
      ctrl.repeat(reverse: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController(ledgrReducedMotion(context));
  }

  @override
  void didUpdateWidget(covariant EditorialBreath oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period && _ctrl != null) {
      _ctrl!.duration = widget.period;
      if (!ledgrReducedMotion(context)) {
        _ctrl!.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = ledgrReducedMotion(context);
    if (reduce || _curve == null) {
      return RepaintBoundary(child: widget.child);
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curve!,
        builder: (context, child) {
          final t = _curve!.value;
          final dy = (t * 2 - 1) * widget.driftY;
          final opacity =
              widget.minOpacity + (widget.maxOpacity - widget.minOpacity) * t;
          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// Stacked upward chevrons with gentle staggered pulse hinting swipe-up Cover -> Browse.
/// Static and calm when system reduced-motion is enabled.
class PulsingSwipeChevrons extends StatefulWidget {
  const PulsingSwipeChevrons({
    super.key,
    required this.color,
    this.size = 18,
    this.count = 2,
  });

  final Color color;
  final double size;
  final int count;

  @override
  State<PulsingSwipeChevrons> createState() => _PulsingSwipeChevronsState();
}

class _PulsingSwipeChevronsState extends State<PulsingSwipeChevrons>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = ledgrReducedMotion(context);
    if (reduce) {
      _ctrl?.stop();
      return;
    }
    final ctrl = _ctrl ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    if (!ctrl.isAnimating) {
      ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = ledgrReducedMotion(context);
    if (reduce || _ctrl == null) {
      return RepaintBoundary(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(widget.count, (i) {
            final alpha = (0.35 + (i * 0.25)).clamp(0.0, 0.85);
            return Align(
              heightFactor: 0.56,
              child: Icon(
                Icons.keyboard_arrow_up_rounded,
                size: widget.size,
                color: widget.color.withValues(alpha: alpha),
              ),
            );
          }),
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl!,
        builder: (context, _) {
          final t = _ctrl!.value;
          final lift = -4.0 * (0.5 - (t - 0.5).abs()) * 2;
          return Transform.translate(
            offset: Offset(0, lift),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(widget.count, (i) {
                final phase = (t + (widget.count - 1 - i) * 0.22) % 1.0;
                final wave = 1.0 - (phase * 2 - 1).abs();
                final alpha = 0.22 + 0.68 * wave;
                return Align(
                  heightFactor: 0.56,
                  child: Icon(
                    Icons.keyboard_arrow_up_rounded,
                    size: widget.size,
                    color: widget.color.withValues(alpha: alpha.clamp(0.0, 1.0)),
                  ),
                );
              }),
            ),
          );
        },
      ),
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
    if (ledgrReducedMotion(context)) return child;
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
    final reduce = ledgrReducedMotion(context);
    final selectedIdx = values.indexOf(selected).clamp(0, values.length - 1);
    final pillColor = activeColor ?? (p.isDark ? p.surfaceElevated : p.surface);
    final outerRadius = p.isSharpMono ? 6.0 : height / 2;
    final innerRadius = p.isSharpMono ? 4.0 : (height - padding * 2) / 2;
    final activeTextColor = activeColor != null
        ? (p.isMono && activeColor == p.accent ? p.accentInk : Colors.white)
        : p.textPrimary;

    if (LedgrGlassScope.of(context)) {
      return GlassSegmentedControl(
        useOwnLayer: true,
        quality: GlassQuality.standard,
        height: height,
        padding: EdgeInsets.all(padding - 1 > 1 ? padding - 1 : 2),
        borderRadius: outerRadius,
        selectedIndex: selectedIdx,
        indicatorColor: activeColor != null
            ? activeColor!.withValues(alpha: p.isDark ? 0.85 : 0.90)
            : (p.isDark ? const Color(0xCC2A2A3B) : const Color(0xF5FFFFFF)),
        activeSelectedColor: activeTextColor,
        backgroundColor: p.isDark
            ? Colors.white.withValues(alpha: p.isOled ? 0.08 : 0.07)
            : Colors.black.withValues(alpha: 0.055),
        selectedTextStyle: TextStyle(
          color: activeTextColor,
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
            HapticFeedback.lightImpact();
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
        borderRadius: BorderRadius.circular(outerRadius),
        border: Border.all(color: p.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemW = constraints.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
                curve: Curves.easeOutBack,
                left: selectedIdx * itemW,
                top: 0,
                bottom: 0,
                width: itemW,
                child: AnimatedContainer(
                  duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(innerRadius),
                    border: Border.all(
                      color: activeColor != null
                          ? activeColor!.withValues(alpha: 0.4)
                          : p.borderStrong,
                    ),
                    boxShadow: p.isDark || p.isSharpMono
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
                  final textColor = active ? activeTextColor : p.textSecondary;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (!active) {
                          HapticFeedback.lightImpact();
                          onChanged(values[i]);
                        }
                      },
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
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
/// When [radius] is omitted, uses [LedgrPalette.cardRadius] (22 on Classic,
/// 24 on Atelier/Mono Soft, 4 on Mono Sharp).
class LedgrCard extends StatelessWidget {
  const LedgrCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius,
    this.color,
    this.borderColor,
    this.onTap,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final resolvedRadius = radius ?? p.cardRadius;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(resolvedRadius),
        border: Border.all(color: borderColor ?? p.border, width: 1),
        boxShadow: p.isDark || p.isSharpMono
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF101223).withValues(alpha: 0.045),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
    if (onTap == null) return box;
    return BouncyTap(onTap: onTap, scaleFactor: 0.982, child: box);
  }
}
