import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../theme/ledgr_theme.dart';
import 'motion.dart';

/// Floating 30-second Undo bar with an animated ticking countdown clock dial.
/// Resets smoothly whenever a new [PendingUndo] token arrives.
class AnimatedUndoBar extends StatefulWidget {
  const AnimatedUndoBar({
    super.key,
    required this.undo,
    required this.onUndo,
    required this.onDismiss,
  });

  final PendingUndo undo;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  @override
  State<AnimatedUndoBar> createState() => _AnimatedUndoBarState();
}

class _AnimatedUndoBarState extends State<AnimatedUndoBar> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  Timer? _secTimer;
  int _secsLeft = 30;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 30),
    );
    _startCountdown();
  }

  @override
  void didUpdateWidget(covariant AnimatedUndoBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.undo.token != widget.undo.token) {
      _startCountdown();
    }
  }

  void _startCountdown() {
    _secTimer?.cancel();
    final remaining = widget.undo.expiresAt.difference(DateTime.now());
    final totalMs = remaining.inMilliseconds.clamp(0, 30000);
    _secsLeft = (totalMs / 1000).ceil().clamp(0, 30);
    _ctrl
      ..duration = Duration(milliseconds: math.max(100, totalMs))
      ..forward(from: 0);

    _secTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final rem = widget.undo.expiresAt.difference(DateTime.now()).inMilliseconds;
      final next = (rem / 1000).ceil().clamp(0, 30);
      if (next != _secsLeft) {
        setState(() => _secsLeft = next);
      }
      if (rem <= 0) {
        _secTimer?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _secTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final bg = p.isOled
        ? const Color(0xFF14141D)
        : (p.isDark ? const Color(0xFF1F1F2B) : const Color(0xFF141626));

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent.withValues(alpha: 0.4)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.42),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            // Animated Countdown Clock Icon
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final remainingFrac = (1.0 - _ctrl.value).clamp(0.0, 1.0);
                return SizedBox(
                  width: 34,
                  height: 34,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(34, 34),
                        painter: _ClockCountdownPainter(
                          progress: remainingFrac,
                          accentColor: remainingFrac < 0.25 ? p.expense : p.accent,
                          handColor: Colors.white,
                        ),
                      ),
                      Positioned(
                        bottom: -1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${_secsLeft}s',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                widget.undo.label,
                style: const TextStyle(
                  color: Color(0xFFF6F6F9),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            BouncyTap(
              onTap: () {
                HapticFeedback.mediumImpact();
                widget.onUndo();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Text(
                  'UNDO',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            GestureDetector(
              onTap: widget.onDismiss,
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.close_rounded, color: Color(0xFF9A9AA9), size: 17),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClockCountdownPainter extends CustomPainter {
  _ClockCountdownPainter({
    required this.progress,
    required this.accentColor,
    required this.handColor,
  });

  final double progress;
  final Color accentColor;
  final Color handColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 3;

    // Outer track
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Sweeping remaining arc
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Ticking clock hand
    final angle = -math.pi / 2 + math.pi * 2 * (1.0 - progress);
    final handEnd = Offset(
      center.dx + math.cos(angle) * (radius * 0.56),
      center.dy + math.sin(angle) * (radius * 0.56),
    );
    canvas.drawLine(
      center,
      handEnd,
      Paint()
        ..color = handColor
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 1.8, Paint()..color = handColor);
  }

  @override
  bool shouldRepaint(covariant _ClockCountdownPainter old) =>
      old.progress != progress || old.accentColor != accentColor;
}
