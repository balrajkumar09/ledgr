import 'dart:math' as math;
import 'dart:ui';

/// Cached pure-Dart SVG `<path d="..."/>` parser supporting all SVG 1.1/2 commands
/// (`M/m`, `L/l`, `H/h`, `V/v`, `C/c`, `S/s`, `Q/q`, `T/t`, `A/a`, `Z/z`) with zero
/// external package dependencies.
final Map<String, Path> _pathCache = {};

Path parseSvgPathCached(String d) {
  return _pathCache.putIfAbsent(d, () => parseSvgPath(d));
}

Path parseSvgPath(String d) {
  final path = Path();
  final len = d.length;
  var i = 0;

  double curX = 0, curY = 0;
  double startX = 0, startY = 0;
  double lastCtrlX = 0, lastCtrlY = 0;
  String lastCmd = '';
  String cmd = '';

  bool isWhitespaceOrComma(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x2C;

  void skipSep() {
    while (i < len && isWhitespaceOrComma(d.codeUnitAt(i))) {
      i++;
    }
  }

  bool isCommandChar(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

  bool hasNumber() {
    skipSep();
    if (i >= len) return false;
    final c = d.codeUnitAt(i);
    return (c >= 0x30 && c <= 0x39) || c == 0x2D || c == 0x2B || c == 0x2E;
  }

  double readNumber() {
    skipSep();
    final start = i;
    if (i < len && (d.codeUnitAt(i) == 0x2B || d.codeUnitAt(i) == 0x2D)) {
      i++;
    }
    while (i < len && d.codeUnitAt(i) >= 0x30 && d.codeUnitAt(i) <= 0x39) {
      i++;
    }
    if (i < len && d.codeUnitAt(i) == 0x2E) {
      i++;
      while (i < len && d.codeUnitAt(i) >= 0x30 && d.codeUnitAt(i) <= 0x39) {
        i++;
      }
    }
    if (i < len && (d.codeUnitAt(i) == 0x65 || d.codeUnitAt(i) == 0x45)) {
      i++;
      if (i < len && (d.codeUnitAt(i) == 0x2B || d.codeUnitAt(i) == 0x2D)) {
        i++;
      }
      while (i < len && d.codeUnitAt(i) >= 0x30 && d.codeUnitAt(i) <= 0x39) {
        i++;
      }
    }
    if (i == start) {
      throw FormatException('Invalid SVG path number at index $start');
    }
    return double.parse(d.substring(start, i));
  }

  int readFlag() {
    skipSep();
    if (i >= len) {
      throw FormatException('Expected SVG arc flag at index $i');
    }
    final ch = d[i++];
    if (ch == '0') return 0;
    if (ch == '1') return 1;
    throw FormatException('Invalid SVG arc flag "$ch" at index ${i - 1}');
  }

  while (true) {
    skipSep();
    if (i >= len) break;
    if (isCommandChar(d.codeUnitAt(i))) {
      cmd = d[i++];
    } else if (cmd.isEmpty) {
      throw FormatException('SVG path must start with command at index $i');
    }

    switch (cmd) {
      case 'M':
      case 'm':
        final rel = cmd == 'm';
        final x = readNumber() + (rel ? curX : 0);
        final y = readNumber() + (rel ? curY : 0);
        path.moveTo(x, y);
        curX = x;
        curY = y;
        startX = x;
        startY = y;
        lastCmd = cmd;
        cmd = rel ? 'l' : 'L';
      case 'L':
      case 'l':
        final rel = cmd == 'l';
        while (hasNumber()) {
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          path.lineTo(x, y);
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'H':
      case 'h':
        final rel = cmd == 'h';
        while (hasNumber()) {
          final x = readNumber() + (rel ? curX : 0);
          path.lineTo(x, curY);
          curX = x;
          lastCmd = cmd;
        }
      case 'V':
      case 'v':
        final rel = cmd == 'v';
        while (hasNumber()) {
          final y = readNumber() + (rel ? curY : 0);
          path.lineTo(curX, y);
          curY = y;
          lastCmd = cmd;
        }
      case 'C':
      case 'c':
        final rel = cmd == 'c';
        while (hasNumber()) {
          final x1 = readNumber() + (rel ? curX : 0);
          final y1 = readNumber() + (rel ? curY : 0);
          final x2 = readNumber() + (rel ? curX : 0);
          final y2 = readNumber() + (rel ? curY : 0);
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          path.cubicTo(x1, y1, x2, y2, x, y);
          lastCtrlX = x2;
          lastCtrlY = y2;
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'S':
      case 's':
        final rel = cmd == 's';
        while (hasNumber()) {
          final usePrev = lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's';
          final x1 = usePrev ? 2 * curX - lastCtrlX : curX;
          final y1 = usePrev ? 2 * curY - lastCtrlY : curY;
          final x2 = readNumber() + (rel ? curX : 0);
          final y2 = readNumber() + (rel ? curY : 0);
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          path.cubicTo(x1, y1, x2, y2, x, y);
          lastCtrlX = x2;
          lastCtrlY = y2;
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'Q':
      case 'q':
        final rel = cmd == 'q';
        while (hasNumber()) {
          final x1 = readNumber() + (rel ? curX : 0);
          final y1 = readNumber() + (rel ? curY : 0);
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          path.quadraticBezierTo(x1, y1, x, y);
          lastCtrlX = x1;
          lastCtrlY = y1;
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'T':
      case 't':
        final rel = cmd == 't';
        while (hasNumber()) {
          final usePrev = lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't';
          final x1 = usePrev ? 2 * curX - lastCtrlX : curX;
          final y1 = usePrev ? 2 * curY - lastCtrlY : curY;
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          path.quadraticBezierTo(x1, y1, x, y);
          lastCtrlX = x1;
          lastCtrlY = y1;
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'A':
      case 'a':
        final rel = cmd == 'a';
        while (hasNumber()) {
          final rx = readNumber();
          final ry = readNumber();
          final rotation = readNumber();
          final largeArc = readFlag() == 1;
          final sweep = readFlag() == 1;
          final x = readNumber() + (rel ? curX : 0);
          final y = readNumber() + (rel ? curY : 0);
          _arcToCubic(path, curX, curY, rx, ry, rotation, largeArc, sweep, x, y);
          curX = x;
          curY = y;
          lastCmd = cmd;
        }
      case 'Z':
      case 'z':
        path.close();
        curX = startX;
        curY = startY;
        lastCmd = cmd;
        cmd = '';
      default:
        throw FormatException('Unsupported SVG path command "$cmd"');
    }
  }
  return path;
}

/// Converts an SVG elliptical arc to cubic Bézier segments (SVG 1.1 Appendix F.6).
void _arcToCubic(
  Path path,
  double x1,
  double y1,
  double rxIn,
  double ryIn,
  double angleDeg,
  bool largeArc,
  bool sweep,
  double x2,
  double y2,
) {
  if (x1 == x2 && y1 == y2) return;
  var rx = rxIn.abs();
  var ry = ryIn.abs();
  if (rx == 0 || ry == 0) {
    path.lineTo(x2, y2);
    return;
  }

  final phi = angleDeg * math.pi / 180.0;
  final cosPhi = math.cos(phi);
  final sinPhi = math.sin(phi);

  final dx = (x1 - x2) / 2.0;
  final dy = (y1 - y2) / 2.0;
  final x1p = cosPhi * dx + sinPhi * dy;
  final y1p = -sinPhi * dx + cosPhi * dy;

  var rxSq = rx * rx;
  var rySq = ry * ry;
  final x1pSq = x1p * x1p;
  final y1pSq = y1p * y1p;

  final lambda = x1pSq / rxSq + y1pSq / rySq;
  if (lambda > 1.0) {
    final s = math.sqrt(lambda);
    rx *= s;
    ry *= s;
    rxSq = rx * rx;
    rySq = ry * ry;
  }

  final num = rxSq * rySq - rxSq * y1pSq - rySq * x1pSq;
  final den = rxSq * y1pSq + rySq * x1pSq;
  final coef = (largeArc == sweep ? -1.0 : 1.0) * math.sqrt(math.max(0.0, num / den));
  final cxp = coef * (rx * y1p / ry);
  final cyp = coef * (-ry * x1p / rx);

  final cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2.0;
  final cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2.0;

  double vecAngle(double ux, double uy, double vx, double vy) {
    final dot = ux * vx + uy * vy;
    final mag = math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
    if (mag == 0) return 0;
    final ratio = (dot / mag).clamp(-1.0, 1.0);
    final sign = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0;
    return sign * math.acos(ratio);
  }

  var theta1 = vecAngle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
  var dTheta = vecAngle(
    (x1p - cxp) / rx,
    (y1p - cyp) / ry,
    (-x1p - cxp) / rx,
    (-y1p - cyp) / ry,
  );
  if (!sweep && dTheta > 0) dTheta -= 2 * math.pi;
  if (sweep && dTheta < 0) dTheta += 2 * math.pi;

  final segments = (dTheta.abs() / (math.pi / 2.0)).ceil().clamp(1, 8);
  final step = dTheta / segments;
  final alpha = math.sin(step) * (math.sqrt(4 + 3 * math.pow(math.tan(step / 2.0), 2)) - 1) / 3.0;

  double mapX(double px, double py) => cosPhi * rx * px - sinPhi * ry * py + cx;
  double mapY(double px, double py) => sinPhi * rx * px + cosPhi * ry * py + cy;

  var t = theta1;
  for (var s = 0; s < segments; s++) {
    final tNext = t + step;
    final cosT = math.cos(t);
    final sinT = math.sin(t);
    final cosN = math.cos(tNext);
    final sinN = math.sin(tNext);

    final c1x = mapX(cosT - alpha * sinT, sinT + alpha * cosT);
    final c1y = mapY(cosT - alpha * sinT, sinT + alpha * cosT);
    final c2x = mapX(cosN + alpha * sinN, sinN - alpha * cosN);
    final c2y = mapY(cosN + alpha * sinN, sinN - alpha * cosN);
    final ex = mapX(cosN, sinN);
    final ey = mapY(cosN, sinN);

    path.cubicTo(c1x, c1y, c2x, c2y, ex, ey);
    t = tNext;
  }
}
