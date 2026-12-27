import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'category_brand_logos_data.dart';
import 'svg_path_parser.dart';

/// Renders any [CategoryBrandLogo] crisply offline using either its authentic
/// Simple Icons vector `<path>` or a bespoke custom-painted Indian/global emblem.
class CategoryBrandLogoTile extends StatelessWidget {
  const CategoryBrandLogoTile({
    super.key,
    required this.logo,
    this.size = 32,
    this.radius = 10,
  });

  final CategoryBrandLogo logo;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final lightBg = logo.bg.computeLuminance() > 0.72;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: logo.bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: (lightBg ? Colors.black : Colors.white).withValues(alpha: lightBg ? 0.12 : 0.14),
          width: 0.75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: logo.svgPath.isNotEmpty
          ? CustomPaint(
              size: Size(size, size),
              painter: _SvgLogoPainter(svgPath: logo.svgPath, color: logo.fg),
            )
          : _buildCustomEmblem(logo, size),
    );
  }
}

class _SvgLogoPainter extends CustomPainter {
  const _SvgLogoPainter({required this.svgPath, required this.color});

  final String svgPath;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = parseSvgPathCached(svgPath);
    final pad = size.shortestSide * 0.21;
    final box = size.shortestSide - pad * 2;
    final scale = box / 24.0;
    canvas.save();
    canvas.translate((size.width - box) / 2, (size.height - box) / 2);
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..isAntiAlias = true
        ..style = PaintingStyle.fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SvgLogoPainter old) =>
      old.svgPath != svgPath || old.color != color;
}

Widget _buildCustomEmblem(CategoryBrandLogo logo, double size) {
  if (_kPaintedCustomEmblems.contains(logo.key)) {
    return CustomPaint(
      size: Size(size, size),
      painter: _CustomCategoryEmblemPainter(logo.key),
    );
  }
  final text = _kCustomMonograms[logo.key] ?? logo.label.substring(0, math.min(2, logo.label.length)).toUpperCase();
  final scale = text.length >= 3 ? 0.26 : (text.length == 2 ? 0.36 : 0.48);
  return Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: logo.fg,
      fontSize: size * scale,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.45,
      height: 1.0,
    ),
  );
}

const Set<String> _kPaintedCustomEmblems = {
  'sonyliv',
  'jiohotstar',
  'disneyplus',
  'zee5',
  'jiocinema',
  'myntra',
  'blinkit',
  'zepto',
  'dominos',
  'pizzahut',
  'rapido',
  'ola',
  'makemytrip',
  'redbus',
  'cred',
  'groww',
  'midjourney',
  'cultfit',
};

const Map<String, String> _kCustomMonograms = {
  'jiosaavn': 'JS',
  'pvr': 'PVR',
  'ajio': 'AJ',
  'meesho': 'm',
  'nykaa': 'NY',
  'dmart': 'DM',
  'jiomart': 'JM',
  'tatacliq': 'CL',
  'croma': 'c',
  'lenskart': 'LK',
  'firstcry': 'fc',
  'decathlon': 'D',
  'subway': 'S',
  'blusmart': 'BS',
  'nammayatri': 'NY',
  'goibibo': 'go',
  'cleartrip': 'ct',
  'ixigo': 'ix',
  'irctc': 'IR',
  'tataplay': 'TP',
  'urbancompany': 'UC',
  'calm': 'C',
  'apollo': 'A+',
  'pharmeasy': 'PE',
  'onemg': '1mg',
};

class _CustomCategoryEmblemPainter extends CustomPainter {
  const _CustomCategoryEmblemPainter(this.key);
  final String key;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    switch (key) {
      case 'sonyliv':
        // Colorful SonyLIV prism play gradient mark
        final rect = Rect.fromLTWH(w * 0.22, h * 0.18, w * 0.56, h * 0.64);
        final path = Path()
          ..moveTo(rect.left, rect.top)
          ..lineTo(rect.right, cy)
          ..lineTo(rect.left, rect.bottom)
          ..close();
        canvas.drawPath(
          path,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF00E5FF), Color(0xFFFFD600), Color(0xFFFF3D00)],
            ).createShader(rect),
        );
        final inner = Path()
          ..moveTo(w * 0.34, h * 0.34)
          ..lineTo(w * 0.62, cy)
          ..lineTo(w * 0.34, h * 0.66)
          ..close();
        canvas.drawPath(inner, Paint()..color = const Color(0xFF0B0B14));
      case 'jiohotstar':
        // Deep blue/magenta backdrop with radiant 7-point gold/white star
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0A43C5), Color(0xFF9C1672)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        final star = Path();
        const spikes = 7;
        for (var i = 0; i < spikes * 2; i++) {
          final r = i.isEven ? w * 0.32 : w * 0.13;
          final a = -math.pi / 2 + i * math.pi / spikes;
          final px = cx + r * math.cos(a);
          final py = cy + r * math.sin(a);
          if (i == 0) {
            star.moveTo(px, py);
          } else {
            star.lineTo(px, py);
          }
        }
        star.close();
        canvas.drawPath(
          star,
          Paint()
            ..shader = const LinearGradient(
              colors: [Colors.white, Color(0xFFFFE57F)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
      case 'disneyplus':
        // Disney+ curved cyan arc over bold D+
        final arc = Paint()
          ..color = const Color(0xFF00D2FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.08
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromLTWH(w * 0.16, h * 0.16, w * 0.68, h * 0.56),
          math.pi * 1.05,
          math.pi * 0.9,
          false,
          arc,
        );
        final bar = Paint()
          ..color = Colors.white
          ..strokeWidth = w * 0.09
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * 0.34, h * 0.58), Offset(w * 0.58, h * 0.58), bar);
        canvas.drawLine(Offset(w * 0.46, h * 0.46), Offset(w * 0.46, h * 0.70), bar);
        canvas.drawCircle(Offset(w * 0.72, h * 0.36), w * 0.06, Paint()..color = const Color(0xFF00D2FF));
      case 'zee5':
        // ZEE5 glowing gradient ring with bold '5'
        canvas.drawCircle(
          Offset(cx, cy),
          w * 0.33,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.09
            ..shader = const SweepGradient(
              colors: [Color(0xFFFF2E93), Color(0xFF7B2FFF), Color(0xFF00D4FF), Color(0xFFFF2E93)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        _drawText(canvas, size, 'Z5', Colors.white, w * 0.34);
      case 'jiocinema':
        // JioCinema magenta-orange gradient with play triangle
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFD9008D), Color(0xFFFF6D00)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        final play = Path()
          ..moveTo(w * 0.38, h * 0.27)
          ..lineTo(w * 0.72, cy)
          ..lineTo(w * 0.38, h * 0.73)
          ..close();
        canvas.drawPath(play, Paint()..color = Colors.white);
      case 'myntra':
        // Authentic Myntra folded colorful M ribbon on clean white tile
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
        final left = Path()
          ..moveTo(w * 0.16, h * 0.72)
          ..lineTo(w * 0.32, h * 0.28)
          ..lineTo(w * 0.50, h * 0.58)
          ..lineTo(w * 0.38, h * 0.72)
          ..close();
        final mid = Path()
          ..moveTo(w * 0.32, h * 0.28)
          ..lineTo(w * 0.50, h * 0.28)
          ..lineTo(w * 0.62, h * 0.72)
          ..lineTo(w * 0.50, h * 0.72)
          ..close();
        final right = Path()
          ..moveTo(w * 0.50, h * 0.58)
          ..lineTo(w * 0.68, h * 0.28)
          ..lineTo(w * 0.84, h * 0.72)
          ..lineTo(w * 0.66, h * 0.72)
          ..close();
        canvas.drawPath(left, Paint()..color = const Color(0xFFFF3F6C));
        canvas.drawPath(mid, Paint()..color = const Color(0xFFFF905A));
        canvas.drawPath(right, Paint()..color = const Color(0xFFF2C210));
      case 'blinkit':
        // Iconic Blinkit yellow square with bold dark 'blink' + green 'it' bar
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFF8CB46));
        _drawText(canvas, size, 'bi', const Color(0xFF111111), w * 0.44);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.24, h * 0.73, w * 0.52, h * 0.09), Radius.circular(w * 0.04)),
          Paint()..color = const Color(0xFF0C831F),
        );
      case 'zepto':
        // Zepto deep purple gradient with coral-red bold Z
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF5A009E), Color(0xFF2B0054)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        final z = Paint()
          ..color = const Color(0xFFFF3269)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.14
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.26, h * 0.28)
            ..lineTo(w * 0.74, h * 0.28)
            ..lineTo(w * 0.26, h * 0.72)
            ..lineTo(w * 0.74, h * 0.72),
          z,
        );
      case 'dominos':
        // Tilted blue & red Domino's tile with white pips
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(-math.pi / 4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-w * 0.34, -h * 0.17, w * 0.33, h * 0.34), Radius.circular(w * 0.06)),
          Paint()..color = const Color(0xFFE31837),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.01, -h * 0.17, w * 0.33, h * 0.34), Radius.circular(w * 0.06)),
          Paint()..color = const Color(0xFF006491),
        );
        final dot = Paint()..color = Colors.white;
        canvas.drawCircle(Offset(-w * 0.175, 0), w * 0.055, dot);
        canvas.drawCircle(Offset(w * 0.12, -h * 0.06), w * 0.045, dot);
        canvas.drawCircle(Offset(w * 0.23, h * 0.06), w * 0.045, dot);
        canvas.restore();
      case 'pizzahut':
        // Iconic Pizza Hut red roof over white bar
        final roof = Path()
          ..moveTo(cx, h * 0.24)
          ..lineTo(w * 0.80, h * 0.56)
          ..lineTo(w * 0.66, h * 0.62)
          ..lineTo(w * 0.34, h * 0.62)
          ..lineTo(w * 0.20, h * 0.56)
          ..close();
        canvas.drawPath(roof, Paint()..color = Colors.white);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.18, h * 0.66, w * 0.64, h * 0.09), Radius.circular(w * 0.04)),
          Paint()..color = Colors.white,
        );
      case 'rapido':
        // Rapido bold yellow with crisp black R mark & speed slash
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFFF9C935));
        _drawText(canvas, size, 'R', const Color(0xFF111111), w * 0.54);
        canvas.drawLine(
          Offset(w * 0.18, h * 0.78),
          Offset(w * 0.82, h * 0.78),
          Paint()
            ..color = const Color(0xFF111111)
            ..strokeWidth = w * 0.075
            ..strokeCap = StrokeCap.round,
        );
      case 'ola':
        // Ola black background with vibrant lime-green O ring
        canvas.drawCircle(
          Offset(cx, cy),
          w * 0.27,
          Paint()
            ..color = const Color(0xFFB4E50D)
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.14,
        );
      case 'makemytrip':
        // MakeMyTrip red rounded badge with bold white/dark my mark
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xFFEB2026), Color(0xFFB71C1C)],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        _drawText(canvas, size, 'my', Colors.white, w * 0.42);
      case 'redbus':
        // redBus white minimalist bus silhouette on red
        final bus = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.08;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.20, h * 0.28, w * 0.60, h * 0.38), Radius.circular(w * 0.10)),
          bus,
        );
        canvas.drawCircle(Offset(w * 0.33, h * 0.70), w * 0.075, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(w * 0.67, h * 0.70), w * 0.075, Paint()..color = Colors.white);
      case 'cred':
        // CRED minimal shield outline
        final sh = Path()
          ..moveTo(w * 0.24, h * 0.20)
          ..lineTo(w * 0.76, h * 0.20)
          ..lineTo(w * 0.76, h * 0.56)
          ..lineTo(cx, h * 0.80)
          ..lineTo(w * 0.24, h * 0.56)
          ..close();
        canvas.drawPath(
          sh,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.075,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.36, h * 0.36)
            ..lineTo(w * 0.64, h * 0.36)
            ..lineTo(w * 0.36, h * 0.54)
            ..lineTo(cx, h * 0.65),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.06,
        );
      case 'groww':
        // Groww circle split with teal hill & indigo base
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: w * 0.35)));
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF5367FF));
        final wave = Path()
          ..moveTo(w * 0.10, h * 0.56)
          ..quadraticBezierTo(w * 0.36, h * 0.32, w * 0.52, h * 0.52)
          ..quadraticBezierTo(w * 0.70, h * 0.34, w * 0.90, h * 0.44)
          ..lineTo(w * 0.90, h * 0.90)
          ..lineTo(w * 0.10, h * 0.90)
          ..close();
        canvas.drawPath(wave, Paint()..color = const Color(0xFF00D09C));
        canvas.restore();
      case 'midjourney':
        // Minimalist sailboat lines representing Midjourney
        final s = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.065
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.24, h * 0.66)
            ..quadraticBezierTo(w * 0.46, h * 0.44, w * 0.44, h * 0.24)
            ..quadraticBezierTo(w * 0.64, h * 0.46, w * 0.72, h * 0.66),
          s,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.72)
            ..quadraticBezierTo(cx, h * 0.64, w * 0.82, h * 0.74),
          s,
        );
      case 'cultfit':
        // cult.fit pink/cyan flame X mark
        final st = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF3278), Color(0xFF00C4FF)],
          ).createShader(Rect.fromLTWH(0, 0, w, h))
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.11
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(w * 0.30, h * 0.30), Offset(w * 0.70, h * 0.70), st);
        canvas.drawLine(Offset(w * 0.70, h * 0.30), Offset(w * 0.30, h * 0.70), st);
    }
  }

  void _drawText(Canvas canvas, Size size, String text, Color color, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
  }

  @override
  bool shouldRepaint(covariant _CustomCategoryEmblemPainter old) => old.key != key;
}
