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

/// Reusable Liquid Glass surface for top bars and floating chrome headers.
/// Automatically falls back to the classic flat background when Liquid Glass is disabled.
class LedgrGlassHeaderBar extends StatelessWidget {
  const LedgrGlassHeaderBar({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = 0,
    this.showBottomHairline = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool showBottomHairline;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    if (!glassOn) {
      return Padding(padding: padding, child: child);
    }

    return GlassContainer(
      useOwnLayer: true,
      settings: ledgrGlassSurfaceSettings(p, blur: 18),
      shape: borderRadius > 0
          ? LiquidRoundedSuperellipse(borderRadius: borderRadius)
          : const LiquidRoundedRectangle(borderRadius: 0),
      padding: padding,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: showBottomHairline
              ? Border(
                  bottom: BorderSide(
                    color: p.isDark
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.black.withValues(alpha: 0.06),
                    width: 0.6,
                  ),
                )
              : null,
        ),
        child: child,
      ),
    );
  }
}

/// Compact square/circular icon button that upgrades to [GlassIconButton]
/// when Liquid Glass is enabled and falls back cleanly when disabled.
class LedgrGlassIconBtn extends StatelessWidget {
  const LedgrGlassIconBtn({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 34,
    this.radius = 11,
    this.active = false,
    this.accentColor,
    this.iconColor,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double radius;
  final bool active;
  final Color? accentColor;
  final Color? iconColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final glassOn = LedgrGlassScope.of(context);
    final resolvedAccent = accentColor ?? p.accent;
    final resolvedIconColor = iconColor ?? (active ? resolvedAccent : p.textPrimary);

    if (glassOn) {
      final btn = GlassIconButton(
        useOwnLayer: true,
        size: size,
        iconSize: size * 0.52,
        shape: GlassIconButtonShape.roundedSquare,
        borderRadius: radius,
        style: active ? GlassButtonStyle.prominent : GlassButtonStyle.filled,
        tintColor: active ? resolvedAccent : null,
        iconColor: active ? Colors.white : resolvedIconColor,
        icon: Icon(icon),
        semanticLabel: tooltip,
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
      );
      return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
    }

    final fallback = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? resolvedAccent.withValues(alpha: 0.18) : p.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: active ? resolvedAccent : p.border),
        ),
        child: Icon(icon, color: resolvedIconColor, size: size * 0.52),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: fallback) : fallback;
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
