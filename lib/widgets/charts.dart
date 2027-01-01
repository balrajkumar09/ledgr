import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';

class DonutSlice {
  const DonutSlice({
    required this.id,
    required this.label,
    required this.value,
    required this.color,
  });

  final String id;
  final String label;
  final double value;
  final Color color;
}

/// Interactive animated donut chart with tap-to-highlight slices and smooth arc reveal.
class AnimatedDonutChart extends StatefulWidget {
  const AnimatedDonutChart({
    super.key,
    required this.slices,
    required this.selectedId,
    required this.onSelect,
    required this.centerTitle,
    required this.centerValue,
    this.centerSubtitle,
    this.size = 216,
    this.strokeWidth = 28,
  });

  final List<DonutSlice> slices;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final String centerTitle;
  final String centerValue;
  final String? centerSubtitle;
  final double size;
  final double strokeWidth;

  @override
  State<AnimatedDonutChart> createState() => _AnimatedDonutChartState();
}

class _AnimatedDonutChartState extends State<AnimatedDonutChart> {
  void _handleTap(TapUpDetails details) {
    if (widget.slices.isEmpty) return;
    final total = widget.slices.fold<double>(0, (a, s) => a + s.value);
    if (total <= 0) return;

    final center = Offset(widget.size / 2, widget.size / 2);
    final pos = details.localPosition - center;
    final dist = pos.distance;
    final outer = widget.size / 2;
    final inner = outer - widget.strokeWidth - 20;
    if (dist < inner || dist > outer + 8) {
      widget.onSelect(null);
      return;
    }

    var angle = math.atan2(pos.dy, pos.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;

    double running = 0;
    for (final s in widget.slices) {
      final sweep = (s.value / total) * math.pi * 2;
      if (angle >= running && angle <= running + sweep) {
        HapticFeedback.selectionClick();
        widget.onSelect(widget.selectedId == s.id ? null : s.id);
        return;
      }
      running += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final styledSlices = p.isMono
        ? List.generate(widget.slices.length, (i) {
            final s = widget.slices[i];
            final rampColor = p.chartRamp[i % p.chartRamp.length];
            return DonutSlice(
              id: s.id,
              label: s.label,
              value: s.value,
              color: rampColor,
            );
          })
        : widget.slices;

    return GestureDetector(
      onTapUp: _handleTap,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1 : 0, end: 1),
              duration: reduce ? Duration.zero : const Duration(milliseconds: 680),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) {
                return CustomPaint(
                  size: Size(widget.size, widget.size),
                  painter: _DonutPainter(
                    slices: styledSlices,
                    selectedId: widget.selectedId,
                    progress: progress,
                    strokeWidth: widget.strokeWidth,
                    trackColor: p.border,
                  ),
                );
              },
            ),
            SizedBox(
              width: widget.size - widget.strokeWidth * 2 - 22,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.centerTitle.toUpperCase(),
                    style: microLabel(
                      p.textSecondary,
                      size: 9.5,
                      spacing: 1.2,
                      fontFamily: p.monoFont,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.centerValue,
                      style: numericStyle(
                        fontFamily: p.displayFont,
                        color: p.heroAccent,
                        size: 22,
                      ),
                    ),
                  ),
                  if (widget.centerSubtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.centerSubtitle!,
                      style: TextStyle(
                        fontFamily: p.monoFont,
                        color: p.textTertiary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.slices,
    required this.selectedId,
    required this.progress,
    required this.strokeWidth,
    required this.trackColor,
  });

  final List<DonutSlice> slices;
  final String? selectedId;
  final double progress;
  final double strokeWidth;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = (size.width - strokeWidth) / 2 - 6;

    canvas.drawCircle(
      center,
      baseRadius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    final total = slices.fold<double>(0, (a, s) => a + s.value);
    if (total <= 0) return;

    final gap = slices.length > 1 ? 0.045 : 0.0;
    var startAngle = -math.pi / 2;
    final maxSweep = math.pi * 2 * progress;
    double drawn = 0;

    for (final s in slices) {
      final rawSweep = (s.value / total) * math.pi * 2;
      if (drawn >= maxSweep) break;
      final sweep = math.min(rawSweep, maxSweep - drawn);
      final adjustedSweep = math.max(0.0, sweep - gap);
      if (adjustedSweep > 0.005) {
        final isSelected = selectedId == s.id;
        final isDimmed = selectedId != null && !isSelected;
        final radius = isSelected ? baseRadius + 4 : baseRadius;
        final paint = Paint()
          ..color = isDimmed ? s.color.withValues(alpha: 0.25) : s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? strokeWidth + 6 : strokeWidth
          ..strokeCap = StrokeCap.butt;

        canvas.drawArc(Rect.fromCircle(center: center, radius: radius), startAngle + gap / 2, adjustedSweep, false, paint);
      }
      startAngle += rawSweep;
      drawn += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.slices != slices || old.selectedId != selectedId || old.progress != progress;
}

/// Cashew-style interactive smooth line/area spending velocity chart with touch scrubber
/// and optional dashed linear budget pace line.
class InteractiveLineAreaChart extends StatefulWidget {
  const InteractiveLineAreaChart({
    super.key,
    required this.points,
    required this.lineColor,
    required this.valueFormatter,
    this.budgetLimit,
    this.height = 178,
  });

  final List<({String label, DateTime date, double cumulative, double dailySpend, double dailyIncome})> points;
  final Color lineColor;
  final String Function(double) valueFormatter;
  final double? budgetLimit;
  final double height;

  @override
  State<InteractiveLineAreaChart> createState() => _InteractiveLineAreaChartState();
}

class _InteractiveLineAreaChartState extends State<InteractiveLineAreaChart> {
  int? _scrubIdx;

  void _updateScrub(Offset localPos, double width) {
    if (widget.points.isEmpty) return;
    final frac = (localPos.dx / width).clamp(0.0, 1.0);
    final idx = (frac * (widget.points.length - 1)).round().clamp(0, widget.points.length - 1);
    if (idx != _scrubIdx) {
      HapticFeedback.selectionClick();
      setState(() => _scrubIdx = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(child: Text('No data in period', style: TextStyle(color: p.textSecondary))),
      );
    }

    final activeIdx = (_scrubIdx ?? (widget.points.length - 1)).clamp(0, widget.points.length - 1);
    final activePt = widget.points[activeIdx];
    final maxData = widget.points.fold<double>(0, (m, e) => math.max(m, e.cumulative));
    final maxVal = math.max(1.0, math.max(maxData, widget.budgetLimit ?? 0) * 1.12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live Scrub Readout Pill
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: widget.lineColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                activePt.label,
                style: TextStyle(color: p.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                widget.valueFormatter(activePt.cumulative),
                style: numericStyle(color: p.textPrimary, size: 14, weight: FontWeight.w800),
              ),
              if (activePt.dailySpend > 0) ...[
                const SizedBox(width: 8),
                Text(
                  '+${widget.valueFormatter(activePt.dailySpend)}',
                  style: numericStyle(color: widget.lineColor, size: 11.5, weight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _updateScrub(d.localPosition, w),
              onHorizontalDragStart: (d) => _updateScrub(d.localPosition, w),
              onHorizontalDragUpdate: (d) => _updateScrub(d.localPosition, w),
              onHorizontalDragEnd: (_) => setState(() => _scrubIdx = null),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (_, progress, _) {
                  return CustomPaint(
                    size: Size(w, widget.height),
                    painter: _LineAreaPainter(
                      points: widget.points,
                      maxVal: maxVal,
                      lineColor: widget.lineColor,
                      paceColor: p.warning,
                      gridColor: p.border,
                      budgetLimit: widget.budgetLimit,
                      activeIndex: activeIdx,
                      isScrubbing: _scrubIdx != null,
                      progress: progress,
                    ),
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.points.first.label, style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
            if (widget.budgetLimit != null && widget.budgetLimit! > 0)
              Row(
                children: [
                  Container(width: 10, height: 2, color: p.warning),
                  const SizedBox(width: 4),
                  Text('Budget Pace', style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
                ],
              )
            else
              Text('Drag to scrub', style: TextStyle(color: p.textTertiary, fontSize: 10)),
            Text(widget.points.last.label, style: TextStyle(color: p.textTertiary, fontSize: 10.5)),
          ],
        ),
      ],
    );
  }
}

class _LineAreaPainter extends CustomPainter {
  _LineAreaPainter({
    required this.points,
    required this.maxVal,
    required this.lineColor,
    required this.paceColor,
    required this.gridColor,
    required this.budgetLimit,
    required this.activeIndex,
    required this.isScrubbing,
    required this.progress,
  });

  final List<({String label, DateTime date, double cumulative, double dailySpend, double dailyIncome})> points;
  final double maxVal;
  final Color lineColor;
  final Color paceColor;
  final Color gridColor;
  final double? budgetLimit;
  final int activeIndex;
  final bool isScrubbing;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final topPad = 12.0;
    final bottomPad = 8.0;
    final usableH = size.height - topPad - bottomPad;

    // Subtle horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + (usableH * i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    Offset ptAt(int idx, double val) {
      final x = points.length <= 1 ? size.width / 2 : (idx / (points.length - 1)) * size.width;
      final y = topPad + usableH * (1 - (val / maxVal).clamp(0.0, 1.0));
      return Offset(x, y);
    }

    // Optional dashed linear budget pace line
    if (budgetLimit != null && budgetLimit! > 0) {
      final p0 = ptAt(0, 0);
      final p1 = ptAt(points.length - 1, budgetLimit!);
      final dashPaint = Paint()
        ..color = paceColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.6;
      const seg = 6.0;
      const gap = 5.0;
      final totalLen = (p1 - p0).distance;
      final dir = (p1 - p0) / (totalLen == 0 ? 1 : totalLen);
      double d = 0;
      while (d < totalLen) {
        final s = p0 + dir * d;
        final e = p0 + dir * math.min(totalLen, d + seg);
        canvas.drawLine(s, e, dashPaint);
        d += seg + gap;
      }
    }

    final path = Path();
    final area = Path();
    final drawCount = math.max(1, (points.length * progress).ceil());

    final coords = <Offset>[];
    for (var i = 0; i < drawCount; i++) {
      coords.add(ptAt(i, points[i].cumulative));
    }

    path.moveTo(coords.first.dx, coords.first.dy);
    area.moveTo(coords.first.dx, size.height - bottomPad);
    area.lineTo(coords.first.dx, coords.first.dy);

    for (var i = 1; i < coords.length; i++) {
      final prev = coords[i - 1];
      final curr = coords[i];
      final midX = (prev.dx + curr.dx) / 2;
      path.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      area.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    area.lineTo(coords.last.dx, size.height - bottomPad);
    area.close();

    // Gradient area fill
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.28),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, topPad, size.width, usableH)),
    );

    // Smooth curve stroke
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    // Crosshair + glowing active dot
    final clampedIdx = activeIndex.clamp(0, points.length - 1);
    final activePos = ptAt(clampedIdx, points[clampedIdx].cumulative);
    if (isScrubbing) {
      canvas.drawLine(
        Offset(activePos.dx, topPad),
        Offset(activePos.dx, size.height - bottomPad),
        Paint()
          ..color = lineColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.2,
      );
    }
    canvas.drawCircle(activePos, isScrubbing ? 9 : 6, Paint()..color = lineColor.withValues(alpha: 0.28));
    canvas.drawCircle(activePos, 4.5, Paint()..color = lineColor);
    canvas.drawCircle(activePos, 2.0, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _LineAreaPainter old) =>
      old.points != points ||
      old.activeIndex != activeIndex ||
      old.isScrubbing != isScrubbing ||
      old.progress != progress ||
      old.lineColor != lineColor;
}

/// Cashew-style side-by-side Period Comparison Bars (Current vs Previous).
class PeriodComparisonCard extends StatelessWidget {
  const PeriodComparisonCard({
    super.key,
    required this.currentExpense,
    required this.previousExpense,
    required this.currentIncome,
    required this.previousIncome,
    required this.formatter,
  });

  final double currentExpense;
  final double previousExpense;
  final double currentIncome;
  final double previousIncome;
  final String Function(double) formatter;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final expDelta = previousExpense > 0
        ? ((currentExpense - previousExpense) / previousExpense) * 100
        : 0.0;
    final incDelta = previousIncome > 0
        ? ((currentIncome - previousIncome) / previousIncome) * 100
        : 0.0;

    return Row(
      children: [
        Expanded(
          child: _compareCol(
            p: p,
            label: 'EXPENSE VS PREV',
            current: currentExpense,
            previous: previousExpense,
            color: p.expense,
            deltaPct: expDelta,
            lowerIsBetter: true,
          ),
        ),
        Container(width: 1, height: 112, color: p.border, margin: const EdgeInsets.symmetric(horizontal: 12)),
        Expanded(
          child: _compareCol(
            p: p,
            label: 'INCOME VS PREV',
            current: currentIncome,
            previous: previousIncome,
            color: p.income,
            deltaPct: incDelta,
            lowerIsBetter: false,
          ),
        ),
      ],
    );
  }

  Widget _compareCol({
    required LedgrPalette p,
    required String label,
    required double current,
    required double previous,
    required Color color,
    required double deltaPct,
    required bool lowerIsBetter,
  }) {
    final maxV = math.max(1.0, math.max(current, previous));
    final good = lowerIsBetter ? deltaPct <= 0 : deltaPct >= 0;
    final deltaColor = good ? p.income : p.expense;
    final arrow = deltaPct >= 0 ? '↑' : '↓';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: microLabel(p.textTertiary, size: 9, spacing: 1.0)),
        const SizedBox(height: 6),
        if (previous > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: deltaColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$arrow ${deltaPct.abs().toStringAsFixed(1)}%',
              style: numericStyle(color: deltaColor, size: 11, weight: FontWeight.w800),
            ),
          )
        else
          Text('First cycle', style: TextStyle(color: p.textTertiary, fontSize: 11)),
        const SizedBox(height: 10),
        SizedBox(
          height: 54,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 450),
                      height: math.max(5.0, 38 * (previous / maxV)),
                      decoration: BoxDecoration(
                        color: p.textTertiary.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Prev', style: TextStyle(color: p.textTertiary, fontSize: 9.5)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 450),
                      height: math.max(5.0, 38 * (current / maxV)),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Now', style: TextStyle(color: p.textPrimary, fontSize: 9.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          formatter(current),
          style: numericStyle(color: p.textPrimary, size: 13),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Animated monthly Income vs Expense paired bar chart.
/// Tapping or scrubbing a bar ONLY highlights it (does not redirect away from Monthly view).
class MonthlyPairedBarChart extends StatelessWidget {
  const MonthlyPairedBarChart({
    super.key,
    required this.series,
    required this.selectedMonthIndex,
    required this.onHighlightMonth,
    this.height = 160,
    this.showIncome = true,
    this.showExpense = true,
  });

  final List<({String label, double income, double expense})> series;
  final int selectedMonthIndex;
  final ValueChanged<int> onHighlightMonth;
  final double height;
  final bool showIncome;
  final bool showExpense;

  void _scrubAt(double dx, double width) {
    if (series.isEmpty || width <= 0) return;
    final idx = ((dx / width) * series.length).floor().clamp(0, series.length - 1);
    if (idx != selectedMonthIndex) {
      HapticFeedback.selectionClick();
      onHighlightMonth(idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxVal = series.fold<double>(
      1,
      (m, e) {
        final inc = showIncome ? e.income : 0.0;
        final exp = showExpense ? e.expense : 0.0;
        return math.max(m, math.max(inc, exp));
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _scrubAt(d.localPosition.dx, width),
          onHorizontalDragStart: (d) => _scrubAt(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) => _scrubAt(d.localPosition.dx, width),
          child: SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(series.length, (i) {
                final item = series[i];
                final active = i == selectedMonthIndex;
                final incFrac = showIncome ? (item.income / maxVal).clamp(0.0, 1.0) : 0.0;
                final expFrac = showExpense ? (item.expense / maxVal).clamp(0.0, 1.0) : 0.0;
                final incBarColor = p.isMono ? p.chartRamp[p.chartRamp.length - 1] : p.income;
                final expBarColor = p.isMono ? p.chartRamp[1] : p.expense;

                return Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 4),
                    decoration: BoxDecoration(
                      color: active ? p.accent.withValues(alpha: 0.14) : Colors.transparent,
                      borderRadius: BorderRadius.circular(p.isSharpMono ? 3 : 8),
                      border: active ? Border.all(color: p.accent.withValues(alpha: 0.45)) : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1.5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (showIncome)
                                  _AnimatedBar(
                                    fraction: incFrac,
                                    color: active ? incBarColor : incBarColor.withValues(alpha: 0.42),
                                  ),
                                if (showIncome && showExpense) const SizedBox(width: 1.5),
                                if (showExpense)
                                  _AnimatedBar(
                                    fraction: expFrac,
                                    color: active ? expBarColor : expBarColor.withValues(alpha: 0.42),
                                  ),
                                if (!showIncome && !showExpense)
                                  _AnimatedBar(
                                    fraction: 0,
                                    color: p.borderStrong,
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.label.substring(0, 1),
                          style: TextStyle(
                            fontFamily: p.monoFont,
                            fontSize: 10.5,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                            color: active ? p.accent : p.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final target = fraction <= 0 ? 3.0 : math.max(5.0, constraints.maxHeight * fraction);
          return Align(
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              height: target,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 6-month trend bars for category drill-down.
class TrendBarChart extends StatelessWidget {
  const TrendBarChart({
    super.key,
    required this.points,
    required this.color,
    required this.labelFormatter,
  });

  final List<({String label, double amount})> points;
  final Color color;
  final String Function(double) labelFormatter;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxVal = points.fold<double>(1, (m, e) => math.max(m, e.amount));

    return SizedBox(
      height: 132,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(points.length, (i) {
          final pt = points[i];
          final frac = (pt.amount / maxVal).clamp(0.0, 1.0);
          final isLatest = i == points.length - 1;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (pt.amount > 0)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labelFormatter(pt.amount),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: isLatest ? FontWeight.w700 : FontWeight.w500,
                          color: isLatest ? p.textPrimary : p.textTertiary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 5),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final h = pt.amount <= 0 ? 4.0 : math.max(8.0, c.maxHeight * frac);
                        return Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 450),
                            curve: Curves.easeOutCubic,
                            height: h,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: isLatest ? color : color.withValues(alpha: 0.36),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    pt.label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isLatest ? FontWeight.w700 : FontWeight.w500,
                      color: isLatest ? p.textPrimary : p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Compact 30-day thin green (income) & red (expense) vertical bar chart with
/// tap AND thumb-drag scrubbing, small corner readout, crisp haptics, and enlarge icon.
class Last30DaysBarChart extends StatefulWidget {
  const Last30DaysBarChart({
    super.key,
    required this.series,
    required this.formatter,
    this.height = 56,
    this.title = 'LAST 30 DAYS',
    this.onEnlarge,
    this.showIncome = true,
    this.showExpense = true,
    this.onToggleIncome,
    this.onToggleExpense,
  });

  final List<({DateTime date, String label, double income, double expense})> series;
  final String Function(double) formatter;
  final double height;
  final String title;
  final VoidCallback? onEnlarge;
  final bool showIncome;
  final bool showExpense;
  final ValueChanged<bool>? onToggleIncome;
  final ValueChanged<bool>? onToggleExpense;

  @override
  State<Last30DaysBarChart> createState() => _Last30DaysBarChartState();
}

class _Last30DaysBarChartState extends State<Last30DaysBarChart> {
  int? _selIdx;

  void _scrub(Offset localPos, double width) {
    if (widget.series.isEmpty || width <= 0) return;
    final frac = (localPos.dx / width).clamp(0.0, 1.0);
    final idx = (frac * (widget.series.length - 1)).round().clamp(0, widget.series.length - 1);
    if (idx != _selIdx) {
      HapticFeedback.selectionClick();
      setState(() => _selIdx = idx);
    }
  }

  Widget _seriesCheck({
    required LedgrPalette p,
    required String label,
    required Color color,
    required bool checked,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
        decoration: BoxDecoration(
          color: checked ? color.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: checked ? color.withValues(alpha: 0.55) : p.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 11.5,
              color: checked ? color : p.textTertiary,
            ),
            const SizedBox(width: 2.5),
            Text(
              label,
              style: TextStyle(
                color: checked ? color : p.textTertiary,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final incColor = p.isMono ? p.chartRamp[p.chartRamp.length - 1] : p.income;
    final expColor = p.isMono ? p.chartRamp[1] : p.expense;
    final barRadius = p.isSharpMono ? 0.5 : 2.0;

    // Scale strictly to the currently checked series so unchecked tall income bars
    // don't flatten smaller daily expense bars!
    final maxVal = widget.series.fold<double>(
      1,
      (m, e) => math.max(
        m,
        math.max(
          widget.showIncome ? e.income : 0.0,
          widget.showExpense ? e.expense : 0.0,
        ),
      ),
    );
    final active = _selIdx != null && _selIdx! < widget.series.length
        ? widget.series[_selIdx!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              widget.title,
              style: microLabel(p.textTertiary, size: 9, spacing: 1.0, fontFamily: p.monoFont),
            ),
            if (widget.onEnlarge != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.lightImpact();
                  widget.onEnlarge!();
                },
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.open_in_full_rounded, size: 12.5, color: p.accent),
                ),
              ),
            ],
            const Spacer(),
            if (active != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(p.isSharpMono ? 3 : 6),
                  border: Border.all(color: p.border),
                ),
                child: Text.rich(
                  TextSpan(
                    style: numericStyle(
                      fontFamily: p.monoFont,
                      color: p.textSecondary,
                      size: 9.8,
                      weight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(text: '${active.label}  ', style: TextStyle(color: p.textPrimary)),
                      if (widget.showIncome)
                        TextSpan(text: '+${widget.formatter(active.income)}', style: TextStyle(color: incColor)),
                      if (widget.showIncome && widget.showExpense) const TextSpan(text: '  '),
                      if (widget.showExpense)
                        TextSpan(text: '-${widget.formatter(active.expense)}', style: TextStyle(color: expColor)),
                    ],
                  ),
                ),
              )
            else ...[
              _seriesCheck(
                p: p,
                label: 'In',
                color: incColor,
                checked: widget.showIncome,
                onTap: widget.onToggleIncome == null
                    ? null
                    : () {
                        // Keep at least one series checked so the graph always stays meaningful.
                        if (widget.showIncome && !widget.showExpense) return;
                        widget.onToggleIncome!(!widget.showIncome);
                      },
              ),
              const SizedBox(width: 5),
              _seriesCheck(
                p: p,
                label: 'Out',
                color: expColor,
                checked: widget.showExpense,
                onTap: widget.onToggleExpense == null
                    ? null
                    : () {
                        if (widget.showExpense && !widget.showIncome) return;
                        widget.onToggleExpense!(!widget.showExpense);
                      },
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _scrub(d.localPosition, width),
              onHorizontalDragStart: (d) => _scrub(d.localPosition, width),
              onHorizontalDragUpdate: (d) => _scrub(d.localPosition, width),
              onLongPressStart: (d) => _scrub(d.localPosition, width),
              onLongPressMoveUpdate: (d) => _scrub(d.localPosition, width),
              onTapUp: (_) => Future.delayed(const Duration(milliseconds: 1600), () {
                if (mounted && _selIdx != null) setState(() => _selIdx = null);
              }),
              child: SizedBox(
                height: widget.height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(widget.series.length, (i) {
                    final e = widget.series[i];
                    final isSel = _selIdx == i;
                    final hasInc = widget.showIncome && e.income > 0;
                    final hasExp = widget.showExpense && e.expense > 0;
                    final incH = hasInc ? math.max(4.0, (e.income / maxVal) * (widget.height - 6)) : 0.0;
                    final expH = hasExp ? math.max(4.0, (e.expense / maxVal) * (widget.height - 6)) : 0.0;
                    final barW = (widget.showIncome && widget.showExpense)
                        ? (isSel ? 3.2 : 2.3)
                        : (isSel ? 5.2 : 3.8);

                    return Expanded(
                      child: Container(
                        alignment: Alignment.bottomCenter,
                        padding: const EdgeInsets.symmetric(horizontal: 0.5),
                        decoration: BoxDecoration(
                          color: isSel ? p.accent.withValues(alpha: 0.22) : Colors.transparent,
                          borderRadius: BorderRadius.circular(p.isSharpMono ? 1 : 3),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (hasInc)
                              Flexible(
                                child: AnimatedContainer(
                                  duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  width: barW,
                                  height: incH,
                                  decoration: BoxDecoration(
                                    color: isSel ? incColor : incColor.withValues(alpha: _selIdx == null ? 0.88 : 0.45),
                                    borderRadius: BorderRadius.circular(barRadius),
                                  ),
                                ),
                              ),
                            if (hasInc && hasExp) const SizedBox(width: 0.7),
                            if (hasExp)
                              Flexible(
                                child: AnimatedContainer(
                                  duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  width: barW,
                                  height: expH,
                                  decoration: BoxDecoration(
                                    color: isSel ? expColor : expColor.withValues(alpha: _selIdx == null ? 0.88 : 0.45),
                                    borderRadius: BorderRadius.circular(barRadius),
                                  ),
                                ),
                              ),
                            if (!hasInc && !hasExp)
                              Container(
                                width: 2.0,
                                height: 2.0,
                                decoration: BoxDecoration(
                                  color: isSel ? p.accent : p.borderStrong,
                                  borderRadius: BorderRadius.circular(barRadius),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
