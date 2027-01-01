import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';
import 'motion.dart';

/// Behavioral spending descriptor displayed in the dedicated italic-serif band
/// on the Mono Cover screen (matches the v4 design system prototype).
class SpendingBehavior {
  const SpendingBehavior({
    required this.word,
    required this.tagline,
    required this.pct,
  });

  final String word;
  final String tagline;
  final double pct;

  /// Maps monthly spend-to-income ratio (0..100+) to a calm editorial adjective.
  static SpendingBehavior forSpendPct(
    double pct, {
    bool isIncome = false,
    bool isPrivate = false,
  }) {
    if (isPrivate) {
      return const SpendingBehavior(word: 'Private', tagline: 'Figures masked', pct: 0);
    }
    final clamped = pct.isFinite ? pct.clamp(0.0, 999.0) : 0.0;
    if (isIncome) {
      return SpendingBehavior(
        word: clamped >= 100 ? 'Strong' : 'Steady',
        tagline: clamped >= 100 ? 'Above baseline flow' : 'Inflow tracked',
        pct: clamped,
      );
    }
    if (clamped <= 25) {
      return SpendingBehavior(word: 'Monk', tagline: 'Ultra-disciplined', pct: clamped);
    }
    if (clamped <= 45) {
      return SpendingBehavior(word: 'Balanced', tagline: 'Steady, healthy pace', pct: clamped);
    }
    if (clamped <= 65) {
      return SpendingBehavior(word: 'Mindful', tagline: 'Comfortable cushion', pct: clamped);
    }
    if (clamped <= 80) {
      return SpendingBehavior(word: 'Elevated', tagline: 'Watch discretionary wants', pct: clamped);
    }
    if (clamped < 100) {
      return SpendingBehavior(word: 'Stretched', tagline: 'Tight cushion remaining', pct: clamped);
    }
    return SpendingBehavior(word: 'Overdrawn', tagline: 'Beyond monthly income', pct: clamped);
  }

  /// Maps savings rate (-100..100) to an editorial adjective for Insights.
  static SpendingBehavior forSavingsRate(
    double ratePct, {
    bool isPrivate = false,
  }) {
    if (isPrivate) {
      return const SpendingBehavior(word: 'Private', tagline: 'Figures masked', pct: 0);
    }
    if (ratePct >= 45) {
      return SpendingBehavior(word: 'Compound', tagline: 'Building rapid runway', pct: ratePct);
    }
    if (ratePct >= 25) {
      return SpendingBehavior(word: 'Focused', tagline: 'Healthy savings rate', pct: ratePct);
    }
    if (ratePct >= 10) {
      return SpendingBehavior(word: 'Steady', tagline: 'Positive net surplus', pct: ratePct);
    }
    if (ratePct >= 0) {
      return SpendingBehavior(word: 'Mindful', tagline: 'Near break-even', pct: ratePct);
    }
    return SpendingBehavior(word: 'Watchful', tagline: 'Outflow exceeds inflow', pct: ratePct);
  }
}

/// Reusable Mono editorial Cover → Browse morph shell.
///
/// - Zero runtime/layout cost when [enabled] is false (Classic, Atelier, or Cover off).
/// - Physically ties Cover → Browse transition to the user's vertical finger drag.
/// - Places the fading `PlayfairDisplay Italic` adjective word in its own dedicated
///   non-overlapping band beneath the hero figure (wrapped in [EditorialBreath]).
/// - Animates hero numerals via [AnimatedMoneyText] on load, period change, or privacy flip.
/// - Keeps [browseChild] wrapped in [RepaintBoundary] and gives it 100% uninterrupted
///   scrolling once Browse is active (`value == 1.0`).
class EditorialCoverShell extends StatefulWidget {
  const EditorialCoverShell({
    super.key,
    required this.enabled,
    required this.eyebrow,
    required this.headingTop,
    required this.headingBottom,
    required this.heroValue,
    required this.heroFormatter,
    required this.heroPeriodKey,
    required this.behavior,
    required this.metaLine,
    required this.browseChild,
    this.isPrivate = false,
    this.heroPrefix = '',
    this.progressFraction,
    this.trailingAction,
    this.compactLabel,
    this.startBrowsing = false,
  });

  final bool enabled;
  final String eyebrow;
  final String headingTop;
  final String headingBottom;
  final double heroValue;
  final String Function(double) heroFormatter;
  final String heroPeriodKey;
  final SpendingBehavior behavior;
  final String metaLine;
  final Widget browseChild;
  final bool isPrivate;
  final String heroPrefix;
  final double? progressFraction;
  final Widget? trailingAction;
  final String? compactLabel;
  final bool startBrowsing;

  @override
  State<EditorialCoverShell> createState() => _EditorialCoverShellState();
}

class _EditorialCoverShellState extends State<EditorialCoverShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(
    vsync: this,
    value: widget.startBrowsing ? 1.0 : 0.0,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 320),
  );

  bool _isBrowsing = false;

  @override
  void initState() {
    super.initState();
    _isBrowsing = widget.startBrowsing;
    _progress.addStatusListener((status) {
      final nowBrowsing = _progress.value >= 0.99;
      if (nowBrowsing != _isBrowsing && mounted) {
        setState(() => _isBrowsing = nowBrowsing);
      }
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _setBrowsing(bool browse, {bool haptic = true}) {
    if (haptic) HapticFeedback.lightImpact();
    final target = browse ? 1.0 : 0.0;
    if (ledgrReducedMotion(context)) {
      _progress.value = target;
      if (_isBrowsing != browse) setState(() => _isBrowsing = browse);
      return;
    }
    _progress.animateTo(
      target,
      curve: Curves.easeOutCubic,
      duration: Duration(milliseconds: browse ? 340 : 300),
    );
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final next = (_progress.value - (d.delta.dy / 290.0)).clamp(0.0, 1.0);
    _progress.value = next;
  }

  void _onDragEnd(DragEndDetails d) {
    final vy = d.primaryVelocity ?? 0;
    final goBrowse = vy < -320 || (vy <= 320 && _progress.value > 0.30);
    _setBrowsing(goBrowse, haptic: goBrowse != _isBrowsing);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.browseChild;

    final p = context.p;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final heroTextStyle = displayHeadingStyle(
      p,
      size: 62,
      color: p.heroAccent,
      weight: FontWeight.w800,
      height: 0.96,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final browseLayer = RepaintBoundary(child: widget.browseChild);
    final compactTitle = widget.compactLabel ?? '${widget.headingTop} ${widget.headingBottom}';

    return AnimatedBuilder(
      animation: _progress,
      child: browseLayer,
      builder: (context, cachedBrowse) {
        final t = Curves.easeOut.transform(_progress.value);
        final coverOpacity = (1.0 - t * 1.48).clamp(0.0, 1.0);
        final coverShiftY = -124.0 * t;
        final coverScale = 1.0 - 0.12 * t;
        final browseShiftY = 96.0 * (1.0 - t);
        final browseOpacity = ((t - 0.12) / 0.88).clamp(0.0, 1.0);
        final compactBarProgress = ((t - 0.42) / 0.58).clamp(0.0, 1.0);
        final showCoverInteractive = t < 0.92;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Browse content layer (never steals scroll once t == 1.0)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: t < 0.88,
                child: Opacity(
                  opacity: browseOpacity,
                  child: Transform.translate(
                    offset: Offset(0, browseShiftY),
                    child: Column(
                      children: [
                        // Compact sticky summary bar (tap or drag down to pull Cover back)
                        if (compactBarProgress > 0.01)
                          ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: compactBarProgress,
                              child: Opacity(
                                opacity: compactBarProgress,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _setBrowsing(false),
                                  onVerticalDragUpdate: _onDragUpdate,
                                  onVerticalDragEnd: _onDragEnd,
                                  child: SafeArea(
                                    bottom: false,
                                    child: Container(
                                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.surfaceElevated.withValues(alpha: 0.92),
                                        borderRadius: BorderRadius.circular(p.isSharpMono ? 4 : 999),
                                        border: Border.all(color: p.borderStrong),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 18,
                                            color: p.textSecondary,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              compactTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: monoLabelStyle(
                                                p,
                                                color: p.textSecondary,
                                                size: 9.8,
                                                spacing: 0.9,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            widget.isPrivate
                                                ? '••••'
                                                : '${widget.heroPrefix}${widget.heroFormatter(widget.heroValue)}',
                                            style: numericStyle(
                                              fontFamily: p.displayFont,
                                              color: p.heroAccent,
                                              size: 12.8,
                                              weight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.accent.withValues(alpha: 0.14),
                                              borderRadius: BorderRadius.circular(
                                                p.isSharpMono ? 3 : 99,
                                              ),
                                              border: Border.all(
                                                color: p.accent.withValues(alpha: 0.35),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: Text(
                                              widget.behavior.word,
                                              style: TextStyle(
                                                fontFamily: p.serifFont,
                                                fontStyle: FontStyle.italic,
                                                color: p.accent,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w400,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: MediaQuery.removePadding(
                            context: context,
                            removeTop: compactBarProgress > 0.5,
                            child: cachedBrowse!,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Full-screen Editorial Cover layer (physically tracks upward finger drag)
            if (coverOpacity > 0.01)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !showCoverInteractive,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: _onDragUpdate,
                    onVerticalDragEnd: _onDragEnd,
                    child: Opacity(
                      opacity: coverOpacity,
                      child: Transform.translate(
                        offset: Offset(0, coverShiftY),
                        child: Transform.scale(
                          scale: coverScale,
                          alignment: Alignment.topCenter,
                          child: SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                14,
                                24,
                                bottomInset + 96,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Top editorial eyebrow + quick utility action
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          widget.eyebrow.toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: monoLabelStyle(
                                            p,
                                            color: p.textTertiary,
                                            size: 10.2,
                                            spacing: 1.5,
                                          ),
                                        ),
                                      ),
                                      if (widget.trailingAction != null)
                                        widget.trailingAction!,
                                    ],
                                  ),

                                  const Spacer(flex: 2),

                                  // Weighted two-line Poster heading
                                  Text(
                                    widget.headingTop,
                                    style: displayHeadingStyle(
                                      p,
                                      size: 38,
                                      color: p.textSecondary,
                                      weight: FontWeight.w500,
                                      height: 1.04,
                                    ),
                                  ),
                                  Text(
                                    widget.headingBottom,
                                    style: displayHeadingStyle(
                                      p,
                                      size: 46,
                                      color: p.textPrimary,
                                      weight: FontWeight.w800,
                                      height: 1.0,
                                    ),
                                  ),

                                  const SizedBox(height: 18),

                                  // Giant auto-scaling rolling hero numeral
                                  SizedBox(
                                    width: double.infinity,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: widget.isPrivate
                                          ? Text('••••••', style: heroTextStyle)
                                          : AnimatedMoneyText(
                                              key: ValueKey(
                                                '${widget.heroPeriodKey}_${widget.isPrivate}',
                                              ),
                                              value: widget.heroValue,
                                              animateFromZero: true,
                                              duration: const Duration(milliseconds: 560),
                                              formatter: (v) =>
                                                  '${widget.heroPrefix}${widget.heroFormatter(v)}',
                                              style: heroTextStyle,
                                            ),
                                    ),
                                  ),

                                  if (widget.progressFraction != null) ...[
                                    const SizedBox(height: 16),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        p.isSharpMono ? 1 : 99,
                                      ),
                                      child: SizedBox(
                                        height: 3.5,
                                        width: double.infinity,
                                        child: Stack(
                                          children: [
                                            Container(color: p.borderStrong),
                                            FractionallySizedBox(
                                              widthFactor: widget.isPrivate
                                                  ? 0.0
                                                  : widget.progressFraction!.clamp(0.0, 1.0),
                                              child: Container(color: p.accent),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 12),

                                  // Subtle Mono summary line
                                  Text(
                                    widget.metaLine,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: monoLabelStyle(
                                      p,
                                      color: p.textSecondary,
                                      size: 10.6,
                                      spacing: 0.7,
                                    ),
                                  ),

                                  const Spacer(flex: 1),

                                  // Dedicated non-overlapping fading italic-serif band
                                  SizedBox(
                                    width: double.infinity,
                                    child: EditorialBreath(
                                      driftY: 5.5,
                                      minOpacity: 0.72,
                                      maxOpacity: 1.0,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              widget.behavior.word,
                                              style: editorialSerifStyle(
                                                p,
                                                size: 72,
                                                color: p.bgWordColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            widget.behavior.tagline,
                                            style: monoLabelStyle(
                                              p,
                                              color: p.textTertiary,
                                              size: 9.8,
                                              spacing: 1.1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  const Spacer(flex: 2),

                                  // Pulsing Swipe-Up Affordance (tappable as well)
                                  Center(
                                    child: BouncyTap(
                                      scaleFactor: 0.92,
                                      onTap: () => _setBrowsing(true),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 6,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PulsingSwipeChevrons(
                                              color: p.accent,
                                              size: 20,
                                              count: 2,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'SWIPE UP TO BROWSE',
                                              style: monoLabelStyle(
                                                p,
                                                color: p.textTertiary,
                                                size: 9.0,
                                                spacing: 1.4,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
