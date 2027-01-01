import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';

/// Broadcasts whether the user has Liquid Glass enabled inside Theme Customisation.
class LedgrGlassScope extends InheritedWidget {
  const LedgrGlassScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LedgrGlassScope>();
    return scope?.enabled ?? false;
  }

  @override
  bool updateShouldNotify(LedgrGlassScope oldWidget) => oldWidget.enabled != enabled;
}

/// Shared optical presets tuned for both dark/OLED and light/Porcelain Ledgr themes.
LiquidGlassSettings ledgrGlassSurfaceSettings(LedgrPalette p, {double? blur}) {
  if (p.isDark) {
    return LiquidGlassSettings(
      blur: blur ?? 16,
      thickness: p.isOled ? 14 : 18,
      glassColor: p.isOled
          ? const Color(0x9908080D)
          : const Color(0x8814141F),
      lightIntensity: p.isOled ? 0.55 : 0.72,
      saturation: 1.25,
    );
  }
  return LiquidGlassSettings(
    blur: blur ?? 16,
    thickness: 16,
    glassColor: const Color(0xA6FFFFFF),
    lightIntensity: 0.9,
    saturation: 1.2,
  );
}

/// Reusable borderless frosted Liquid Glass surface for top bars and pinned headers.
/// Set [useBackdrop] to `true` ONLY when scrolling content passes directly underneath
/// the header; static Column headers use a zero-cost translucent surface so list scrolling
/// stays silky smooth at 60/120 Hz on Android.
class LedgrGlassHeaderBar extends StatelessWidget {
  const LedgrGlassHeaderBar({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = 0,
    this.showBottomHairline = false,
    this.useBackdrop = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool showBottomHairline;
  final bool useBackdrop;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    if (!glassOn) {
      return Padding(padding: padding, child: child);
    }

    final content = Padding(padding: padding, child: child);
    final inner = _buildBorderlessFrost(p, content);
    if (!useBackdrop) return inner;
    return borderRadius > 0
        ? ClipRRect(borderRadius: BorderRadius.circular(borderRadius), child: inner)
        : ClipRect(child: inner);
  }

  Widget _buildBorderlessFrost(LedgrPalette p, Widget content) {
    final topTint = p.isOled
        ? const Color(0xE6000000)
        : (p.isDark ? p.bg.withValues(alpha: 0.88) : p.bg.withValues(alpha: 0.90));
    final bottomTint = p.isOled
        ? const Color(0xCC000000)
        : (p.isDark ? p.bg.withValues(alpha: 0.72) : p.bg.withValues(alpha: 0.78));
    final tint = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topTint, bottomTint],
        ),
        border: showBottomHairline
            ? Border(
                bottom: BorderSide(
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.05),
                  width: 0.5,
                ),
              )
            : null,
      ),
      child: content,
    );

    if (!useBackdrop) return tint;
    return Stack(
      children: [
        const Positioned.fill(
          child: ProgressiveBlur(
            maxSigma: 14,
            direction: ProgressiveBlurDirection.topToBottom,
            falloff: 1.2,
          ),
        ),
        tint,
      ],
    );
  }
}

/// Compact square/circular icon button that upgrades to [GlassIconButton]
/// using the lightweight [GlassQuality.standard] tier (zero extra GPU backdrop readback
/// on every scroll frame) when Liquid Glass is enabled.
class LedgrGlassIconBtn extends StatelessWidget {
  const LedgrGlassIconBtn({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 34,
    this.radius,
    this.active = false,
    this.accentColor,
    this.iconColor,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double? radius;
  final bool active;
  final Color? accentColor;
  final Color? iconColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    final resolvedAccent = accentColor ?? p.accent;
    final resolvedRadius = radius ?? p.buttonRadius;
    final activeFg = p.isMono && resolvedAccent == p.accent ? p.accentInk : Colors.white;
    final resolvedIconColor = iconColor ?? (active ? resolvedAccent : p.textPrimary);

    if (glassOn) {
      final btn = GlassIconButton(
        useOwnLayer: true,
        quality: GlassQuality.standard,
        size: size,
        iconSize: size * 0.52,
        shape: GlassIconButtonShape.roundedSquare,
        borderRadius: resolvedRadius,
        style: active ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        tintColor: active ? resolvedAccent : null,
        iconColor: active ? activeFg : resolvedIconColor,
        icon: Icon(icon),
        semanticLabel: tooltip,
        onPressed: () {
          HapticFeedback.lightImpact();
          onTap();
        },
      );
      return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
    }

    final fallback = _GlassPressScale(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? resolvedAccent.withValues(alpha: 0.18) : p.surface,
          borderRadius: BorderRadius.circular(resolvedRadius),
          border: Border.all(color: active ? resolvedAccent : p.border),
        ),
        child: Icon(icon, color: resolvedIconColor, size: size * 0.52),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: fallback) : fallback;
  }
}

class _GlassPressScale extends StatefulWidget {
  const _GlassPressScale({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_GlassPressScale> createState() => _GlassPressScaleState();
}

class _GlassPressScaleState extends State<_GlassPressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 95),
    reverseDuration: const Duration(milliseconds: 190),
  );

  bool get _reduce => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduce;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: reduce ? null : (_) => _ctrl.forward(),
      onTapUp: reduce ? null : (_) => _ctrl.reverse(),
      onTapCancel: reduce ? null : () => _ctrl.reverse(),
      onTap: widget.onTap,
      child: reduce
          ? widget.child
          : AnimatedBuilder(
              animation: _ctrl,
              builder: (_, child) => Transform.scale(
                scale: 1.0 - 0.08 * _ctrl.value,
                child: child,
              ),
              child: widget.child,
            ),
    );
  }
}

/// Settings list toggle row that uses [GlassSwitch] (with lifted crystal thumb lens)
/// when Liquid Glass is enabled and falls back to Material [SwitchListTile] when disabled.
class LedgrGlassSwitchTile extends StatelessWidget {
  const LedgrGlassSwitchTile({
    super.key,
    required this.secondary,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.activeColor,
  });

  final Widget secondary;
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    final resolvedActive = activeColor ?? p.accent;

    if (!glassOn) {
      return SwitchListTile(
        secondary: secondary,
        title: title,
        subtitle: subtitle,
        value: value,
        activeThumbColor: resolvedActive,
        onChanged: onChanged,
      );
    }

    return ListTile(
      leading: secondary,
      title: title,
      subtitle: subtitle,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      trailing: GlassSwitch(
        value: value,
        activeColor: resolvedActive,
        inactiveColor: p.isDark
            ? Colors.white.withValues(alpha: 0.18)
            : Colors.black.withValues(alpha: 0.12),
        width: 56,
        height: 30,
        onChanged: onChanged,
      ),
    );
  }
}
