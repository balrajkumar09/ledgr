import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import '../services/insights_engine.dart';
import '../theme/ledgr_theme.dart';

// ──────────────────────────────────────────────────────────────
// Phase 1: Cash Flow & Wealth Charts
// ──────────────────────────────────────────────────────────────

/// Concise mobile-friendly Cash Flow Sankey (Income -> Pool -> Top Categories + Saved).
class SankeyFlowChart extends StatelessWidget {
  const SankeyFlowChart({
    super.key,
    required this.data,
    required this.fmt,
    required this.hidden,
  });

  final SankeyFlowData data;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (data.targets.isEmpty && data.totalIncome <= 0) {
      return _emptyMsg(p, 'No income or expense flows in this cycle.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: math.max(150.0, data.targets.length * 26.0),
            width: double.infinity,
            child: CustomPaint(
              painter: _SankeyPainter(data: data, palette: p),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: data.targets.map((t) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: Color(t.colorValue), shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                Text(
                  '${t.label} ${hidden ? '•••' : fmt(t.amount)}',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 10.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SankeyPainter extends CustomPainter {
  _SankeyPainter({required this.data, required this.palette});
  final SankeyFlowData data;
  final LedgrPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final targets = data.targets;
    if (targets.isEmpty) return;

    final totalOut = targets.fold<double>(0, (s, t) => s + t.amount);
    if (totalOut <= 0) return;

    const barW = 12.0;
    const gap = 6.0;
    final usableH = size.height - gap * (targets.length - 1);
    final leftH = (usableH * 0.78).clamp(40.0, size.height - 16);
    final leftTop = (size.height - leftH) / 2;

    // Source node (Income / Pool)
    final srcPaint = Paint()..color = palette.income;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, leftTop, barW, leftH), const Radius.circular(6)),
      srcPaint,
    );

    double srcY = leftTop;
    double dstY = 0;
    final x0 = barW + 2;
    final x1 = size.width - barW - 2;
    final midX = (x0 + x1) / 2;

    for (final t in targets) {
      final frac = (t.amount / totalOut).clamp(0.0, 1.0);
      final srcSlice = leftH * frac;
      final dstSlice = math.max(5.0, usableH * frac);

      final path = Path()
        ..moveTo(x0, srcY)
        ..cubicTo(midX, srcY, midX, dstY, x1, dstY)
        ..lineTo(x1, dstY + dstSlice)
        ..cubicTo(midX, dstY + dstSlice, midX, srcY + srcSlice, x0, srcY + srcSlice)
        ..close();

      canvas.drawPath(
        path,
        Paint()..color = Color(t.colorValue).withValues(alpha: palette.isDark ? 0.42 : 0.34),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(size.width - barW, dstY, barW, dstSlice),
          const Radius.circular(4),
        ),
        Paint()..color = Color(t.colorValue),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: t.label,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 9.8,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * 0.45);
      if (dstSlice >= 10) {
        tp.paint(canvas, Offset(size.width - barW - 8 - tp.width, dstY + (dstSlice - tp.height) / 2));
      }

      srcY += srcSlice;
      dstY += dstSlice + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SankeyPainter oldDelegate) => oldDelegate.data != data || oldDelegate.palette != palette;
}

/// Interactive cumulative Spending Pace / Burn-Up chart with scrub tooltip.
class SpendingPaceChart extends StatefulWidget {
  const SpendingPaceChart({
    super.key,
    required this.data,
    required this.fmt,
    required this.hidden,
  });

  final SpendingPaceData data;
  final String Function(double) fmt;
  final bool hidden;

  @override
  State<SpendingPaceChart> createState() => _SpendingPaceChartState();
}

class _SpendingPaceChartState extends State<SpendingPaceChart> {
  int? _hoverDayIdx;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final d = widget.data;
    final statusColor = switch (d.status) {
      'over_budget' => p.expense,
      'fast' => p.warning,
      _ => p.income,
    };
    final statusText = switch (d.status) {
      'over_budget' => 'Over budget',
      'fast' => 'Above pace',
      _ => 'On track',
    };

    final idx = _hoverDayIdx?.clamp(0, d.daysInCycle - 1);
    final actualVal = idx != null && idx < d.cumulativeActual.length ? d.cumulativeActual[idx] : d.totalSpent;
    final idealVal = idx != null ? d.cumulativeIdeal[idx] : d.cumulativeIdeal[math.min(d.elapsedDays - 1, d.daysInCycle - 1)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                statusText,
                style: TextStyle(color: statusColor, fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
            const Spacer(),
            Text(
              idx != null
                  ? 'Day ${idx + 1}: ${widget.hidden ? '•••' : widget.fmt(actualVal)} vs ${widget.hidden ? '•••' : widget.fmt(idealVal)}'
                  : 'Projected: ${widget.hidden ? '•••' : widget.fmt(d.projectedTotal)}',
              style: TextStyle(color: p.textSecondary, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onHorizontalDragUpdate: (det) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null || box.size.width <= 0) return;
            final next = ((det.localPosition.dx / box.size.width) * d.daysInCycle).floor().clamp(0, d.daysInCycle - 1);
            if (next != _hoverDayIdx) {
              HapticFeedback.selectionClick();
              setState(() => _hoverDayIdx = next);
            }
          },
          onHorizontalDragEnd: (_) => setState(() => _hoverDayIdx = null),
          onTapDown: (det) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null || box.size.width <= 0) return;
            final next = ((det.localPosition.dx / box.size.width) * d.daysInCycle).floor().clamp(0, d.daysInCycle - 1);
            HapticFeedback.selectionClick();
            setState(() => _hoverDayIdx = next);
          },
          onTapUp: (_) => setState(() => _hoverDayIdx = null),
          child: RepaintBoundary(
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: CustomPaint(
                painter: _PacePainter(
                  data: d,
                  palette: p,
                  lineColor: statusColor,
                  hoverIdx: idx,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Day 1', style: TextStyle(color: p.textTertiary, fontSize: 10)),
            Text(
              d.budgetLimit > 0
                  ? 'Budget ceiling: ${widget.hidden ? '•••' : widget.fmt(d.budgetLimit)}'
                  : 'Day ${d.elapsedDays}/${d.daysInCycle} · Touch & drag to scrub',
              style: TextStyle(color: p.textTertiary, fontSize: 10),
            ),
            Text('Day ${d.daysInCycle}', style: TextStyle(color: p.textTertiary, fontSize: 10)),
          ],
        ),
      ],
    );
  }
}

class _PacePainter extends CustomPainter {
  _PacePainter({
    required this.data,
    required this.palette,
    required this.lineColor,
    this.hoverIdx,
  });

  final SpendingPaceData data;
  final LedgrPalette palette;
  final Color lineColor;
  final int? hoverIdx;

  @override
  void paint(Canvas canvas, Size size) {
    final maxY = math.max(
      1.0,
      math.max(
        data.budgetLimit,
        math.max(
          data.projectedTotal,
          data.cumulativeActual.isEmpty ? 1.0 : data.cumulativeActual.last,
        ),
      ) * 1.12,
    );
    final total = math.max(1, data.daysInCycle - 1);
    double xAt(int i) => (i / total) * size.width;
    double yAt(double v) => size.height - 8 - ((v / maxY) * (size.height - 16));

    // Grid lines
    final gridPaint = Paint()
      ..color = palette.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = yAt((maxY / 3) * i);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Budget ceiling line
    if (data.budgetLimit > 0) {
      _drawDashedLine(
        canvas,
        Offset(0, yAt(data.budgetLimit)),
        Offset(size.width, yAt(data.budgetLimit)),
        Paint()
          ..color = palette.expense.withValues(alpha: 0.6)
          ..strokeWidth = 1.4,
      );
    }

    // Ideal diagonal pace
    final idealPath = Path();
    for (var i = 0; i < data.cumulativeIdeal.length; i++) {
      final pt = Offset(xAt(i), yAt(data.cumulativeIdeal[i]));
      if (i == 0) {
        idealPath.moveTo(pt.dx, pt.dy);
      } else {
        idealPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      idealPath,
      Paint()
        ..color = palette.textTertiary.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Actual cumulative area + line
    if (data.cumulativeActual.isNotEmpty) {
      final actualPath = Path();
      final fillPath = Path()..moveTo(xAt(0), yAt(0));
      for (var i = 0; i < data.cumulativeActual.length; i++) {
        final pt = Offset(xAt(i), yAt(data.cumulativeActual[i]));
        if (i == 0) {
          actualPath.moveTo(pt.dx, pt.dy);
        } else {
          actualPath.lineTo(pt.dx, pt.dy);
        }
        fillPath.lineTo(pt.dx, pt.dy);
      }
      final lastIdx = data.cumulativeActual.length - 1;
      fillPath
        ..lineTo(xAt(lastIdx), yAt(0))
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [lineColor.withValues(alpha: 0.28), lineColor.withValues(alpha: 0.0)],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
      canvas.drawPath(
        actualPath,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );

      // Dashed projection to end of cycle
      if (lastIdx < data.daysInCycle - 1) {
        _drawDashedLine(
          canvas,
          Offset(xAt(lastIdx), yAt(data.cumulativeActual.last)),
          Offset(xAt(data.daysInCycle - 1), yAt(data.projectedTotal)),
          Paint()
            ..color = lineColor.withValues(alpha: 0.65)
            ..strokeWidth = 1.8,
        );
      }

      // Current day dot
      canvas.drawCircle(Offset(xAt(lastIdx), yAt(data.cumulativeActual.last)), 4.5, Paint()..color = lineColor);
    }

    // Hover crosshair
    if (hoverIdx != null) {
      final hx = xAt(hoverIdx!);
      canvas.drawLine(
        Offset(hx, 0),
        Offset(hx, size.height),
        Paint()
          ..color = palette.accent.withValues(alpha: 0.7)
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PacePainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.hoverIdx != hoverIdx || oldDelegate.palette != palette;
}

class SavingsRateChart extends StatelessWidget {
  const SavingsRateChart({super.key, required this.points, this.targetPct = 20});
  final List<SavingsRatePoint> points;
  final int targetPct;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (points.isEmpty) return _emptyMsg(p, 'Not enough data yet.');
    return Column(
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: 136,
            width: double.infinity,
            child: CustomPaint(
              painter: _SavingsRatePainter(points: points, palette: p, targetPct: targetPct),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: points.map((pt) {
            final col = pt.ratePct >= targetPct
                ? p.income
                : (pt.ratePct >= 0 ? p.warning : p.expense);
            return Expanded(
              child: Column(
                children: [
                  Text(
                    '${pt.ratePct.toStringAsFixed(0)}%',
                    style: TextStyle(color: col, fontSize: 9.6, fontWeight: FontWeight.w800),
                  ),
                  Text(pt.label, style: TextStyle(color: p.textTertiary, fontSize: 9.2)),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SavingsRatePainter extends CustomPainter {
  _SavingsRatePainter({required this.points, required this.palette, required this.targetPct});
  final List<SavingsRatePoint> points;
  final LedgrPalette palette;
  final int targetPct;

  @override
  void paint(Canvas canvas, Size size) {
    final minVal = math.min(-10.0, points.map((e) => e.ratePct).reduce(math.min));
    final maxVal = math.max(targetPct + 15.0, points.map((e) => e.ratePct).reduce(math.max));
    final span = math.max(1.0, maxVal - minVal);
    double yAt(double v) => size.height - 8 - ((v - minVal) / span) * (size.height - 16);

    final zeroY = yAt(0);
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()..color = palette.borderStrong..strokeWidth = 1.1,
    );

    final targetY = yAt(targetPct.toDouble());
    _drawDashedLine(
      canvas,
      Offset(0, targetY),
      Offset(size.width, targetY),
      Paint()..color = palette.income.withValues(alpha: 0.5)..strokeWidth = 1.3,
    );

    final slot = size.width / points.length;
    final barW = (slot * 0.48).clamp(8.0, 28.0);
    for (var i = 0; i < points.length; i++) {
      final pt = points[i];
      final cx = slot * i + slot / 2;
      final top = math.min(zeroY, yAt(pt.ratePct));
      final bot = math.max(zeroY, yAt(pt.ratePct));
      final col = pt.ratePct >= targetPct ? palette.income : (pt.ratePct >= 0 ? palette.warning : palette.expense);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(cx - barW / 2, top, cx + barW / 2, math.max(top + 3, bot)),
          const Radius.circular(6),
        ),
        Paint()..color = col.withValues(alpha: 0.85),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SavingsRatePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.targetPct != targetPct;
}

class FixedVariableBarChart extends StatelessWidget {
  const FixedVariableBarChart({
    super.key,
    required this.split,
    required this.fmt,
    required this.hidden,
  });

  final FixedVariableSplit split;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (split.total <= 0) return _emptyMsg(p, 'No expenses logged in this cycle.');
    final fixedFlex = (split.fixedPct * 1000).round().clamp(0, 1000);
    final varFlex = math.max(0, 1000 - fixedFlex);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 18,
            child: Row(
              children: [
                if (fixedFlex > 0) Expanded(flex: fixedFlex, child: Container(color: p.accent)),
                if (varFlex > 0) Expanded(flex: varFlex, child: Container(color: p.warning)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _legendItem(
                p,
                color: p.accent,
                title: 'Fixed / Recurring (${split.fixedCount})',
                value: hidden ? '•••' : '${fmt(split.fixedAmount)} · ${(split.fixedPct * 100).toStringAsFixed(0)}%',
              ),
            ),
            Expanded(
              child: _legendItem(
                p,
                color: p.warning,
                title: 'Variable / One-off (${split.variableCount})',
                value: hidden ? '•••' : '${fmt(split.variableAmount)} · ${((1 - split.fixedPct) * 100).toStringAsFixed(0)}%',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class TransferFeesChart extends StatelessWidget {
  const TransferFeesChart({
    super.key,
    required this.points,
    required this.fmt,
    required this.hidden,
  });

  final List<TransferFeePoint> points;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxFee = points.fold<double>(0, (m, e) => math.max(m, e.totalFee));
    if (maxFee <= 0) return _emptyMsg(p, 'No transfer or convenience fees in the last 6 months.');
    return SizedBox(
      height: 108,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: points.map((pt) {
          final h = (pt.totalFee / maxFee) * 62;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  hidden ? '••' : (pt.totalFee > 0 ? fmt(pt.totalFee) : '0'),
                  style: TextStyle(color: p.textSecondary, fontSize: 9.2, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  height: math.max(4, h),
                  width: 22,
                  decoration: BoxDecoration(
                    color: pt.totalFee > 0 ? p.warning : p.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(pt.label, style: TextStyle(color: p.textTertiary, fontSize: 9.8)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class NetWorthAreaChart extends StatelessWidget {
  const NetWorthAreaChart({
    super.key,
    required this.points,
    required this.fmt,
    required this.hidden,
  });

  final List<NetWorthPoint> points;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (points.length < 2) return _emptyMsg(p, 'Add more history to plot Net Worth trend.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: 165,
            width: double.infinity,
            child: CustomPaint(painter: _NetWorthPainter(points: points, palette: p)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: points.map((pt) {
            return Expanded(
              child: Text(
                pt.label,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textTertiary, fontSize: 9.8),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _dotLegend(p, p.income, 'Assets'),
            const SizedBox(width: 12),
            _dotLegend(p, p.expense, 'Liabilities'),
            const SizedBox(width: 12),
            _dotLegend(p, p.accent, 'Net Worth'),
            const Spacer(),
            Text(
              hidden ? '••••' : fmt(points.last.netWorth),
              style: TextStyle(color: p.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ],
    );
  }
}

class _NetWorthPainter extends CustomPainter {
  _NetWorthPainter({required this.points, required this.palette});
  final List<NetWorthPoint> points;
  final LedgrPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final maxAsset = points.fold<double>(1, (m, e) => math.max(m, e.assets));
    final maxLiab = points.fold<double>(0, (m, e) => math.max(m, e.liabilities));
    final totalSpan = math.max(1.0, maxAsset + maxLiab) * 1.12;
    double yAt(double v) => 8 + ((maxAsset * 1.06 - v) / totalSpan) * (size.height - 16);
    double xAt(int i) => (i / math.max(1, points.length - 1)) * size.width;

    final zeroY = yAt(0);
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), Paint()..color = palette.borderStrong);

    // Assets area above zero
    final assetFill = Path()..moveTo(xAt(0), zeroY);
    for (var i = 0; i < points.length; i++) {
      assetFill.lineTo(xAt(i), yAt(points[i].assets));
    }
    assetFill
      ..lineTo(xAt(points.length - 1), zeroY)
      ..close();
    canvas.drawPath(assetFill, Paint()..color = palette.income.withValues(alpha: 0.22));

    // Liabilities area below zero
    if (maxLiab > 0) {
      final liabFill = Path()..moveTo(xAt(0), zeroY);
      for (var i = 0; i < points.length; i++) {
        liabFill.lineTo(xAt(i), yAt(-points[i].liabilities));
      }
      liabFill
        ..lineTo(xAt(points.length - 1), zeroY)
        ..close();
      canvas.drawPath(liabFill, Paint()..color = palette.expense.withValues(alpha: 0.24));
    }

    // Net worth line
    final nwPath = Path();
    for (var i = 0; i < points.length; i++) {
      final pt = Offset(xAt(i), yAt(points[i].netWorth));
      if (i == 0) {
        nwPath.moveTo(pt.dx, pt.dy);
      } else {
        nwPath.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(
      nwPath,
      Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(Offset(xAt(i), yAt(points[i].netWorth)), 3.2, Paint()..color = palette.accent);
    }
  }

  @override
  bool shouldRepaint(covariant _NetWorthPainter oldDelegate) => oldDelegate.points != points;
}

class NetWorthWaterfallChart extends StatelessWidget {
  const NetWorthWaterfallChart({
    super.key,
    required this.steps,
    required this.fmt,
    required this.hidden,
  });

  final List<WaterfallStep> steps;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    return Column(
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: 132,
            width: double.infinity,
            child: CustomPaint(painter: _WaterfallPainter(steps: steps, palette: p)),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: steps.map((s) {
            final col = s.isTotal
                ? p.textPrimary
                : (s.delta >= 0 ? p.income : p.expense);
            return Expanded(
              child: Column(
                children: [
                  Text(
                    hidden ? '••' : fmt(s.delta),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: col, fontSize: 9.2, fontWeight: FontWeight.w800),
                  ),
                  Text(s.label, style: TextStyle(color: p.textTertiary, fontSize: 9.8)),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _WaterfallPainter extends CustomPainter {
  _WaterfallPainter({required this.steps, required this.palette});
  final List<WaterfallStep> steps;
  final LedgrPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    if (steps.isEmpty) return;
    double minV = 0;
    double maxV = 1;
    for (final s in steps) {
      minV = math.min(minV, math.min(s.start, s.end));
      maxV = math.max(maxV, math.max(s.start, s.end));
    }
    final span = math.max(1.0, maxV - minV) * 1.1;
    double yAt(double v) => size.height - 8 - ((v - minV) / span) * (size.height - 16);

    final slot = size.width / steps.length;
    final barW = (slot * 0.56).clamp(16.0, 38.0);
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final cx = slot * i + slot / 2;
      final top = math.min(yAt(s.start), yAt(s.end));
      final bot = math.max(yAt(s.start), yAt(s.end));
      final col = s.isTotal
          ? palette.accent
          : (s.delta >= 0 ? palette.income : palette.expense);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(cx - barW / 2, top, cx + barW / 2, math.max(top + 3, bot)),
          const Radius.circular(6),
        ),
        Paint()..color = col.withValues(alpha: s.isTotal ? 0.8 : 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaterfallPainter oldDelegate) => oldDelegate.steps != steps;
}

class AllocationBarChart extends StatelessWidget {
  const AllocationBarChart({
    super.key,
    required this.slices,
    required this.fmt,
    required this.hidden,
  });

  final List<AllocationSlice> slices;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (slices.isEmpty) return _emptyMsg(p, 'No positive asset balances included in net worth.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 18,
            child: Row(
              children: slices.map((s) {
                return Expanded(
                  flex: math.max(1, (s.pct * 1000).round()),
                  child: Container(color: Color(s.colorValue)),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...slices.map((s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: Color(s.colorValue), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.label,
                      style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    hidden ? '•••' : '${fmt(s.amount)}  ·  ${(s.pct * 100).toStringAsFixed(0)}%',
                    style: TextStyle(color: p.textSecondary, fontSize: 11.4, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            )),
      ],
    );
  }
}

class CardUtilizationList extends StatelessWidget {
  const CardUtilizationList({
    super.key,
    required this.items,
    required this.fmt,
    required this.hidden,
    this.warnPct = 30,
    this.highPct = 70,
  });

  final List<CardUtilizationItem> items;
  final String Function(double) fmt;
  final bool hidden;
  final int warnPct;
  final int highPct;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (items.isEmpty) return _emptyMsg(p, 'Set a credit limit on any card to track utilization.');
    final warnFrac = (warnPct / 100.0).clamp(0.05, 0.9);
    final highFrac = (highPct / 100.0).clamp(warnFrac + 0.05, 0.98);
    return Column(
      children: items.map((c) {
        final col = c.pct >= highFrac ? p.expense : (c.pct >= warnFrac ? p.warning : p.income);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    hidden ? '••%' : '${(c.pct * 100).toStringAsFixed(0)}% · ${fmt(c.used)} / ${fmt(c.limit)}',
                    style: TextStyle(color: col, fontSize: 10.8, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              LayoutBuilder(builder: (_, box) {
                final w = box.maxWidth;
                return Stack(
                  children: [
                    Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    Container(
                      height: 8,
                      width: (w * c.pct.clamp(0.0, 1.0)),
                      decoration: BoxDecoration(
                        color: col,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    Positioned(left: w * warnFrac, top: 0, bottom: 0, child: Container(width: 1.5, color: p.bg)),
                    Positioned(left: w * highFrac, top: 0, bottom: 0, child: Container(width: 1.5, color: p.bg)),
                  ],
                );
              }),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class UpcomingTimelineCardBody extends StatelessWidget {
  const UpcomingTimelineCardBody({
    super.key,
    required this.data,
    required this.fmt,
    required this.hidden,
  });

  final UpcomingTimelineData data;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final sufficient = data.projectedNet >= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (sufficient ? p.income : p.expense).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: (sufficient ? p.income : p.expense).withValues(alpha: 0.36)),
          ),
          child: Row(
            children: [
              Icon(
                sufficient ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                color: sufficient ? p.income : p.expense,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hidden
                      ? 'Cash sufficiency masked (Privacy Mode)'
                      : 'Liquid: ${fmt(data.liquidBalance)} · Upcoming out: ${fmt(data.totalOutflows)} · Projected: ${fmt(data.projectedNet)}',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (data.events.isEmpty)
          _emptyMsg(p, 'No upcoming bills or recurring items in the next 30 days.')
        else
          ...data.events.take(8).map((e) {
            final col = e.isInflow
                ? p.income
                : (e.kind == 'card_due' ? p.expense : (e.kind == 'card_bill' ? const Color(0xFF5BC0FF) : p.warning));
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      DateFormat('MMM d').format(e.date),
                      style: TextStyle(color: p.textTertiary, fontSize: 10.2, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        Text(e.subtitle, style: TextStyle(color: p.textTertiary, fontSize: 9.8)),
                      ],
                    ),
                  ),
                  Text(
                    hidden ? '•••' : fmt(e.amount),
                    style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class VerificationFreshnessBar extends StatelessWidget {
  const VerificationFreshnessBar({super.key, required this.data});
  final VerificationFreshness data;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (data.totalEligible == 0) return _emptyMsg(p, 'No Bank or Wallet accounts eligible for verification.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                if (data.verified > 0) Expanded(flex: data.verified, child: Container(color: p.income)),
                if (data.overdue > 0) Expanded(flex: data.overdue, child: Container(color: p.warning)),
                if (data.unverified > 0) Expanded(flex: data.unverified, child: Container(color: p.textTertiary.withValues(alpha: 0.4))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _dotLegend(p, p.income, 'Verified (${data.verified})'),
            const SizedBox(width: 12),
            _dotLegend(p, p.warning, 'Due (${data.overdue})'),
            const SizedBox(width: 12),
            _dotLegend(p, p.textTertiary, 'Unverified (${data.unverified})'),
          ],
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Phase 2: Habits, Categories & Tags Charts
// ──────────────────────────────────────────────────────────────

class SpendingHeatmapGrid extends StatefulWidget {
  const SpendingHeatmapGrid({
    super.key,
    required this.data,
    required this.fmt,
    required this.hidden,
  });

  final SpendingHeatmapData data;
  final String Function(double) fmt;
  final bool hidden;

  @override
  State<SpendingHeatmapGrid> createState() => _SpendingHeatmapGridState();
}

class _SpendingHeatmapGridState extends State<SpendingHeatmapGrid> {
  HeatmapCell? _selected;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final cells = widget.data.cells;
    final weeks = (cells.length / 7).ceil();

    Color colorForLevel(int lvl) {
      return switch (lvl) {
        0 => p.income.withValues(alpha: p.isDark ? 0.34 : 0.25),
        1 => p.accent.withValues(alpha: 0.35),
        2 => p.warning.withValues(alpha: 0.55),
        3 => p.expense.withValues(alpha: 0.72),
        _ => p.expense,
      };
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _pillStat(p, 'No-spend days', '${widget.data.noSpendDays}', p.income),
            const SizedBox(width: 8),
            _pillStat(p, 'Current streak', '${widget.data.currentNoSpendStreak}d', p.accent),
            const SizedBox(width: 8),
            _pillStat(p, 'Best', '${widget.data.longestNoSpendStreak}d', p.warning),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            children: List.generate(weeks, (w) {
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Column(
                  children: List.generate(7, (d) {
                    final idx = w * 7 + d;
                    if (idx >= cells.length) return const SizedBox(width: 16, height: 16);
                    final cell = cells[idx];
                    final active = _selected?.date == cell.date;
                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selected = cell);
                      },
                      child: Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: colorForLevel(cell.level),
                          borderRadius: BorderRadius.circular(4),
                          border: active ? Border.all(color: p.textPrimary, width: 1.5) : null,
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              _selected == null
                  ? 'Tap a square to inspect day spend'
                  : '${DateFormat('MMM d').format(_selected!.date)}: ${_selected!.spend <= 0 ? 'No spend' : (widget.hidden ? '•••' : widget.fmt(_selected!.spend))}',
              style: TextStyle(color: p.textSecondary, fontSize: 10.8, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            for (var i = 0; i <= 4; i++)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(left: 3),
                decoration: BoxDecoration(
                  color: colorForLevel(i),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _pillStat(LedgrPalette p, String label, String val, Color col) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
          decoration: BoxDecoration(
            color: col.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Text(val, style: TextStyle(color: col, fontSize: 13.5, fontWeight: FontWeight.w800)),
              Text(label, style: TextStyle(color: p.textTertiary, fontSize: 9.2)),
            ],
          ),
        ),
      );
}

class WeekdayBarsChart extends StatelessWidget {
  const WeekdayBarsChart({
    super.key,
    required this.items,
    required this.fmt,
    required this.hidden,
  });

  final List<WeekdayAverage> items;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxAvg = items.fold<double>(1, (m, e) => math.max(m, e.avgSpend));
    return SizedBox(
      height: 112,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: items.map((d) {
          final isPeak = d.avgSpend >= maxAvg * 0.99 && maxAvg > 1;
          final h = (d.avgSpend / maxAvg) * 66;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  hidden ? '••' : fmt(d.avgSpend),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textTertiary, fontSize: 8.6, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Container(
                  height: math.max(4, h),
                  width: 22,
                  decoration: BoxDecoration(
                    color: isPeak ? p.expense : p.accent.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  d.label,
                  style: TextStyle(
                    color: isPeak ? p.textPrimary : p.textTertiary,
                    fontSize: 10,
                    fontWeight: isPeak ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class ExpenseHistogramChart extends StatelessWidget {
  const ExpenseHistogramChart({
    super.key,
    required this.buckets,
    required this.fmt,
    required this.hidden,
  });

  final List<HistogramBucket> buckets;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxCnt = buckets.fold<int>(1, (m, e) => math.max(m, e.count));
    return Column(
      children: buckets.map((b) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Text(b.label, style: TextStyle(color: p.textSecondary, fontSize: 10.8, fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: Stack(
                  children: [
                    Container(
                      height: 16,
                      decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(6)),
                    ),
                    FractionallySizedBox(
                      widthFactor: (b.count / maxCnt).clamp(0.0, 1.0),
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: Text(
                  hidden ? '${b.count} tx' : '${b.count} · ${fmt(b.totalAmount)}',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textTertiary, fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class CategoryTreemap extends StatelessWidget {
  const CategoryTreemap({
    super.key,
    required this.items,
    required this.fmt,
    required this.hidden,
  });

  final List<TreemapNode> items;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (items.isEmpty) return _emptyMsg(p, 'No expenses to display in treemap.');
    final total = items.fold<double>(0, (s, e) => s + e.amount);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: items.map((n) {
        final pct = total > 0 ? (n.amount / total) : 0.0;
        final widthFrac = (pct * 2.2).clamp(0.29, 0.99);
        final deltaStr = n.deltaPct == null
            ? ''
            : ' · ${n.deltaPct! >= 0 ? '+' : ''}${n.deltaPct!.toStringAsFixed(0)}%';
        return LayoutBuilder(builder: (_, box) {
          final tileW = (box.maxWidth - 6) * widthFrac;
          return Container(
            width: tileW.clamp(90.0, box.maxWidth),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Color(n.colorValue).withValues(alpha: p.isDark ? 0.28 : 0.18),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Color(n.colorValue).withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textPrimary, fontSize: 11.4, fontWeight: FontWeight.w800),
                ),
                if (n.parentLabel != null)
                  Text(
                    n.parentLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textTertiary, fontSize: 9.2),
                  ),
                const SizedBox(height: 3),
                Text(
                  hidden ? '•••' : '${fmt(n.amount)}$deltaStr',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textSecondary, fontSize: 10.2, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          );
        });
      }).toList(),
    );
  }
}

class MomSlopeChart extends StatelessWidget {
  const MomSlopeChart({
    super.key,
    required this.items,
    required this.fmt,
    required this.hidden,
  });

  final List<MomSlopeItem> items;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (items.isEmpty) return _emptyMsg(p, 'Need current and previous month entries to compare.');
    final maxV = items.fold<double>(1, (m, e) => math.max(m, math.max(e.prevAmount, e.currAmount)));
    return Column(
      children: items.map((e) {
        final up = e.delta > 0;
        final col = up ? p.expense : p.income;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      e.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    hidden ? '•••' : '${up ? '+' : ''}${fmt(e.delta)}',
                    style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              LayoutBuilder(builder: (_, box) {
                final w = box.maxWidth - 10;
                final px = 5 + (e.prevAmount / maxV) * w;
                final cx = 5 + (e.currAmount / maxV) * w;
                return SizedBox(
                  height: 14,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Container(height: 2, color: p.border),
                      Positioned(
                        left: math.min(px, cx),
                        width: math.max(2, (cx - px).abs()),
                        child: Container(height: 3.5, color: col.withValues(alpha: 0.7)),
                      ),
                      Positioned(
                        left: px - 4,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: p.textTertiary, shape: BoxShape.circle),
                        ),
                      ),
                      Positioned(
                        left: cx - 5,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: col, shape: BoxShape.circle),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class TagAnalyticsCardBody extends StatelessWidget {
  const TagAnalyticsCardBody({
    super.key,
    required this.tags,
    required this.fmt,
    required this.hidden,
  });

  final List<TagMetric> tags;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (tags.isEmpty) return _emptyMsg(p, 'No #tagged expenses in this cycle yet.');
    final maxV = tags.fold<double>(1, (m, e) => math.max(m, e.totalSpend));
    return Column(
      children: tags.map((t) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('#${t.tag}', style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  Text('${t.txCount} tx', style: TextStyle(color: p.textTertiary, fontSize: 10)),
                  const Spacer(),
                  Text(
                    hidden ? '•••' : '${fmt(t.totalSpend)}  (avg ${fmt(t.avgTicket)})',
                    style: TextStyle(color: p.textSecondary, fontSize: 10.6, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: (t.totalSpend / maxV).clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: p.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation(p.accent),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Phase 3: Budgets Bullet Matrix & Account/Card Deep Dive Charts
// ──────────────────────────────────────────────────────────────

class BudgetBulletCardBody extends StatelessWidget {
  const BudgetBulletCardBody({
    super.key,
    required this.data,
    required this.fmt,
    required this.hidden,
  });

  final BudgetDeepDiveData data;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    if (data.items.isEmpty) return _emptyMsg(p, 'No budgets configured yet.');

    Color dotCol(BudgetDotState s) => switch (s) {
          BudgetDotState.over => p.expense,
          BudgetDotState.near => p.warning,
          BudgetDotState.under => p.income,
          BudgetDotState.none => p.surfaceElevated,
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (data.unbudgetedSpend > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: p.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              hidden
                  ? 'Unbudgeted share hidden (Privacy Mode)'
                  : 'Unbudgeted spend: ${fmt(data.unbudgetedSpend)} (${(data.unbudgetedPct * 100).toStringAsFixed(0)}% of month)',
              style: TextStyle(color: p.warning, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 10),
        ],
        ...data.items.map((b) {
          final col = b.pct > 1
              ? p.expense
              : (b.pct >= b.alertThreshold ? p.warning : p.income);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      hidden ? '••%' : '${fmt(b.spent)} / ${fmt(b.limit)}',
                      style: TextStyle(color: col, fontSize: 10.6, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                LayoutBuilder(builder: (_, box) {
                  final w = box.maxWidth;
                  return Stack(
                    children: [
                      Container(
                        height: 9,
                        decoration: BoxDecoration(color: p.surfaceElevated, borderRadius: BorderRadius.circular(5)),
                      ),
                      Container(
                        height: 9,
                        width: w * b.pct.clamp(0.0, 1.0),
                        decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5)),
                      ),
                      Positioned(
                        left: (w * b.expectedPctToday).clamp(0.0, w - 2),
                        top: 0,
                        bottom: 0,
                        child: Container(width: 2.2, color: p.textPrimary),
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('6m: ', style: TextStyle(color: p.textTertiary, fontSize: 9.2)),
                    for (var i = 0; i < b.history6m.length; i++)
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(color: dotCol(b.history6m[i]), shape: BoxShape.circle),
                      ),
                    const Spacer(),
                    Text(
                      'Tick = ideal pace (${(b.expectedPctToday * 100).toStringAsFixed(0)}%)',
                      style: TextStyle(color: p.textTertiary, fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}

class RunningBalanceChart extends StatefulWidget {
  const RunningBalanceChart({
    super.key,
    required this.points,
    required this.fmt,
    required this.hidden,
  });

  final List<BalanceCurvePoint> points;
  final String Function(double) fmt;
  final bool hidden;

  @override
  State<RunningBalanceChart> createState() => _RunningBalanceChartState();
}

class _RunningBalanceChartState extends State<RunningBalanceChart> {
  int? _hoverIdx;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final pts = widget.points;
    if (pts.length < 2) return _emptyMsg(p, 'Not enough history for balance curve.');
    final idx = _hoverIdx?.clamp(0, pts.length - 1);
    final activePt = idx != null ? pts[idx] : pts.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              DateFormat('MMM d').format(activePt.date),
              style: TextStyle(color: p.textTertiary, fontSize: 10.8, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Text(
              widget.hidden ? '••••' : widget.fmt(activePt.balance),
              style: TextStyle(color: p.textPrimary, fontSize: 12.2, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onHorizontalDragUpdate: (det) {
            final box = context.findRenderObject() as RenderBox?;
            if (box == null || box.size.width <= 0) return;
            final next = ((det.localPosition.dx / box.size.width) * pts.length).floor().clamp(0, pts.length - 1);
            if (next != _hoverIdx) {
              HapticFeedback.selectionClick();
              setState(() => _hoverIdx = next);
            }
          },
          onHorizontalDragEnd: (_) => setState(() => _hoverIdx = null),
          child: RepaintBoundary(
            child: SizedBox(
              height: 136,
              width: double.infinity,
              child: CustomPaint(painter: _BalanceCurvePainter(points: pts, palette: p, hoverIdx: idx)),
            ),
          ),
        ),
      ],
    );
  }
}

class _BalanceCurvePainter extends CustomPainter {
  _BalanceCurvePainter({required this.points, required this.palette, this.hoverIdx});
  final List<BalanceCurvePoint> points;
  final LedgrPalette palette;
  final int? hoverIdx;

  @override
  void paint(Canvas canvas, Size size) {
    final minV = points.map((e) => e.balance).reduce(math.min);
    final maxV = points.map((e) => e.balance).reduce(math.max);
    final span = math.max(1.0, maxV - minV) * 1.15;
    double yAt(double v) => size.height - 10 - ((v - (minV - span * 0.05)) / span) * (size.height - 20);
    double xAt(int i) => (i / math.max(1, points.length - 1)) * size.width;

    final path = Path();
    final fill = Path()..moveTo(xAt(0), size.height);
    for (var i = 0; i < points.length; i++) {
      final pt = Offset(xAt(i), yAt(points[i].balance));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      fill.lineTo(pt.dx, pt.dy);
    }
    fill
      ..lineTo(xAt(points.length - 1), size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.accent.withValues(alpha: 0.25), palette.accent.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    if (hoverIdx != null) {
      final hx = xAt(hoverIdx!);
      final hy = yAt(points[hoverIdx!].balance);
      canvas.drawLine(Offset(hx, 0), Offset(hx, size.height), Paint()..color = palette.borderStrong);
      canvas.drawCircle(Offset(hx, hy), 4.5, Paint()..color = palette.accent);
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceCurvePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.hoverIdx != hoverIdx;
}

class CycleBillHistoryChart extends StatelessWidget {
  const CycleBillHistoryChart({
    super.key,
    required this.cycles,
    required this.fmt,
    required this.hidden,
  });

  final List<CycleBillPoint> cycles;
  final String Function(double) fmt;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final maxV = cycles.fold<double>(1, (m, e) => math.max(m, e.amount));
    final avg = cycles.isEmpty ? 0.0 : cycles.fold<double>(0, (s, e) => s + e.amount) / cycles.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Avg bill: ${hidden ? '•••' : fmt(avg)}',
          style: TextStyle(color: p.textSecondary, fontSize: 10.8, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 112,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: cycles.map((c) {
              final h = (c.amount / maxV) * 66;
              final overAvg = c.amount > avg * 1.1 && avg > 0;
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      hidden ? '••' : fmt(c.amount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textTertiary, fontSize: 8.8, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: math.max(4, h),
                      width: 24,
                      decoration: BoxDecoration(
                        color: overAvg ? p.expense : p.accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(c.label, style: TextStyle(color: p.textTertiary, fontSize: 9.8)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Shared Drawing Helpers
// ──────────────────────────────────────────────────────────────

Widget _emptyMsg(LedgrPalette p, String msg) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textTertiary, fontSize: 11.8),
        ),
      ),
    );

Widget _legendItem(LedgrPalette p, {required Color color, required String title, required String value}) => Row(
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: p.textTertiary, fontSize: 9.6), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(value, style: TextStyle(color: p.textPrimary, fontSize: 11.2, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    );

Widget _dotLegend(LedgrPalette p, Color col, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: p.textSecondary, fontSize: 10.2, fontWeight: FontWeight.w600)),
      ],
    );

void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 5, double gap = 4}) {
  final dx = b.dx - a.dx;
  final dy = b.dy - a.dy;
  final dist = math.sqrt(dx * dx + dy * dy);
  if (dist <= 0) return;
  final ux = dx / dist;
  final uy = dy / dist;
  double pos = 0;
  while (pos < dist) {
    final end = math.min(pos + dash, dist);
    canvas.drawLine(Offset(a.dx + ux * pos, a.dy + uy * pos), Offset(a.dx + ux * end, a.dy + uy * end), paint);
    pos += dash + gap;
  }
}
