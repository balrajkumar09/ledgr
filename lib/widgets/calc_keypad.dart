import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';
import 'motion.dart';

/// Single-handed thumb-friendly keypad:
/// - Default compact layout: digits, `00`, negative `±/−`, `⌫`, `÷×+` ops toggle, and `DONE`.
/// - Toggling `÷×+` seamlessly resizes the grid to reveal `+`, `-`, `×`, `÷`, and `=`.
class CalcKeypad extends StatefulWidget {
  const CalcKeypad({
    super.key,
    required this.onKey,
    required this.onToggleNegative,
    required this.onBackspace,
    required this.onClear,
    required this.onEvaluate,
    required this.onDone,
    required this.accentColor,
    this.showEvaluate = false,
    this.initialShowOps = false,
  });

  final ValueChanged<String> onKey;
  final VoidCallback onToggleNegative;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onEvaluate;
  final VoidCallback onDone;
  final Color accentColor;
  final bool showEvaluate;
  final bool initialShowOps;

  @override
  State<CalcKeypad> createState() => _CalcKeypadState();
}

class _CalcKeypadState extends State<CalcKeypad> {
  late bool _showOps = widget.initialShowOps;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final reduce = ledgrReducedMotion(context);
    final keyRadius = p.isSharpMono ? 6.0 : (p.isAtelier ? 16.0 : 13.0);
    final doneFg = wcagContrastRatio(Colors.white, widget.accentColor) >=
            wcagContrastRatio(const Color(0xFF0D1016), widget.accentColor)
        ? Colors.white
        : const Color(0xFF0D1016);

    Widget btn({
      required String label,
      Widget? child,
      VoidCallback? onTap,
      VoidCallback? onLong,
      Color? bg,
      Color? fg,
      double fontSize = 20,
      FontWeight fontWeight = FontWeight.w600,
      Color? borderColor,
      int flex = 1,
      double height = 50,
    }) {
      return Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: BouncyTap(
            scaleFactor: 0.92,
            haptic: false,
            onTap: () {
              HapticFeedback.lightImpact();
              if (onTap != null) {
                onTap();
              } else {
                widget.onKey(label);
              }
            },
            onLongPress: onLong,
            child: AnimatedContainer(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: height,
              decoration: BoxDecoration(
                color: bg ?? (p.isOled ? const Color(0xFF0E0E14) : (p.isDark ? const Color(0xFF171721) : p.surface)),
                borderRadius: BorderRadius.circular(keyRadius),
                border: Border.all(color: borderColor ?? p.border),
              ),
              alignment: Alignment.center,
              child: child ??
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: p.displayFont,
                      color: fg ?? p.textPrimary,
                      fontSize: fontSize,
                      fontWeight: fontWeight,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
            ),
          ),
        ),
      );
    }

    final opBg = p.surfaceElevated;
    final opFg = widget.accentColor;

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      decoration: BoxDecoration(
        color: p.isOled ? const Color(0xFF030305) : (p.isDark ? const Color(0xFF0D0D13) : p.surfaceElevated.withValues(alpha: 0.65)),
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: AnimatedSize(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        child: _showOps
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    btn(label: '1'),
                    btn(label: '2'),
                    btn(label: '3'),
                    btn(label: '÷', bg: opBg, fg: opFg, fontSize: 21),
                    btn(
                      label: '',
                      bg: opBg,
                      onTap: widget.onBackspace,
                      onLong: () {
                        HapticFeedback.mediumImpact();
                        widget.onClear();
                      },
                      child: Icon(Icons.backspace_outlined, color: p.textSecondary, size: 19),
                    ),
                  ]),
                  Row(children: [
                    btn(label: '4'),
                    btn(label: '5'),
                    btn(label: '6'),
                    btn(label: '×', bg: opBg, fg: opFg, fontSize: 21),
                    btn(
                      label: '±',
                      bg: opBg,
                      fg: opFg,
                      fontSize: 19,
                      onTap: widget.onToggleNegative,
                    ),
                  ]),
                  Row(children: [
                    btn(label: '7'),
                    btn(label: '8'),
                    btn(label: '9'),
                    btn(label: '-', bg: opBg, fg: opFg, fontSize: 22),
                    btn(label: '+', bg: opBg, fg: opFg, fontSize: 21),
                  ]),
                  Row(children: [
                    btn(label: '00', fontSize: 17),
                    btn(label: '0'),
                    btn(label: '.'),
                    btn(
                      label: '123',
                      bg: opBg,
                      fg: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      borderColor: widget.accentColor.withValues(alpha: 0.45),
                      onTap: () => setState(() => _showOps = false),
                    ),
                    btn(
                      label: widget.showEvaluate ? '=' : '✓',
                      bg: widget.showEvaluate ? opBg : widget.accentColor,
                      fg: widget.showEvaluate ? opFg : doneFg,
                      fontSize: widget.showEvaluate ? 22 : 20,
                      fontWeight: FontWeight.w800,
                      borderColor: widget.showEvaluate ? widget.accentColor.withValues(alpha: 0.5) : widget.accentColor,
                      onTap: () {
                        if (widget.showEvaluate) {
                          widget.onEvaluate();
                        } else {
                          HapticFeedback.mediumImpact();
                          widget.onDone();
                        }
                      },
                    ),
                  ]),
                  if (widget.showEvaluate)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          btn(
                            label: 'DONE',
                            height: 44,
                            bg: widget.accentColor,
                            fg: doneFg,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            borderColor: widget.accentColor,
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onDone();
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    btn(label: '1'),
                    btn(label: '2'),
                    btn(label: '3'),
                    btn(
                      label: '',
                      bg: opBg,
                      onTap: widget.onBackspace,
                      onLong: () {
                        HapticFeedback.mediumImpact();
                        widget.onClear();
                      },
                      child: Icon(Icons.backspace_outlined, color: p.textSecondary, size: 20),
                    ),
                  ]),
                  Row(children: [
                    btn(label: '4'),
                    btn(label: '5'),
                    btn(label: '6'),
                    btn(
                      label: '−',
                      bg: opBg,
                      fg: opFg,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      onTap: widget.onToggleNegative,
                    ),
                  ]),
                  Row(children: [
                    btn(label: '7'),
                    btn(label: '8'),
                    btn(label: '9'),
                    btn(
                      label: '÷×+',
                      bg: opBg,
                      fg: opFg,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      onTap: () => setState(() => _showOps = true),
                    ),
                  ]),
                  Row(children: [
                    btn(label: '00', fontSize: 18),
                    btn(label: '0'),
                    btn(label: '.'),
                    btn(
                      label: 'DONE',
                      bg: widget.accentColor,
                      fg: doneFg,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      borderColor: widget.accentColor,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        widget.onDone();
                      },
                    ),
                  ]),
                ],
              ),
      ),
    );
  }
}
