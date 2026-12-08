import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'theme.dart';

const artNames = ['popcorn', 'combo', 'samosa', 'nachos', 'roll', 'cup', 'mug', 'bottle', 'cone'];

/// Small drawn food pictures, so a theater needs no photos to start.
class FoodArt extends StatelessWidget {
  const FoodArt(this.name, {super.key, this.size = 76, this.faded = false});
  final String name;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Opacity(
      opacity: faded ? .4 : 1,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.hues.raised,
          borderRadius: BorderRadius.circular(size * .3),
        ),
        child: CustomPaint(painter: _FoodPainter(name)),
      ),
    ),
  );
}

class _FoodPainter extends CustomPainter {
  _FoodPainter(this.name);
  final String name;

  static const _butter = Color(0xFFFFE2A0), _gold = Color(0xFFF3BD62), _red = Color(0xFFE88787);
  static const _white = Color(0xFFFFFBF4), _brown = Color(0xFF9A6B54), _green = Color(0xFF8CC79A);
  static const _blue = Color(0xFF9CC8EE);

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100); // Everything below is drawn on a 100 by 100 grid.
    switch (name) {
      case 'combo':
        c.save();
        c.translate(-9, 5);
        c.scale(.9);
        _popcorn(c);
        c.restore();
        c.save();
        c.translate(40, 30);
        c.scale(.62);
        _cup(c);
        c.restore();
      case 'samosa':
        _poly(c, _gold, [(50, 24), (82, 74), (18, 74)], 9);
        _poly(c, _butter, [(50, 34), (60, 70), (28, 70)], 5);
        c.drawOval(const Rect.fromLTWH(60, 66, 26, 15), _p(_green));
      case 'nachos':
        _poly(c, _gold, [(34, 22), (52, 62), (18, 56)], 5);
        _poly(c, _butter, [(64, 20), (82, 56), (46, 62)], 5);
        _poly(c, _gold, [(50, 32), (66, 66), (34, 66)], 5);
        c.drawCircle(const Offset(46, 52), 4, _p(_red));
        c.drawCircle(const Offset(66, 46), 4, _p(_green));
        c.drawPath(
          Path()
            ..moveTo(16, 60)
            ..lineTo(84, 60)
            ..quadraticBezierTo(80, 84, 50, 84)
            ..quadraticBezierTo(20, 84, 16, 60),
          _p(_red),
        );
      case 'roll':
        c.save();
        c.translate(50, 50);
        c.rotate(.6);
        _rr(c, _butter, -17, -34, 34, 68, 16);
        c.drawOval(const Rect.fromLTWH(-15, -34, 30, 18), _p(_brown));
        c.drawCircle(const Offset(-5, -26), 4, _p(_green));
        c.drawCircle(const Offset(6, -25), 4, _p(_red));
        _rr(c, _white, -18, 0, 36, 35, 10);
        c.restore();
      case 'cup':
        _cup(c);
      case 'mug':
        c.drawArc(const Rect.fromLTWH(58, 42, 28, 26), -pi / 2, pi, false, _p(_white, 7));
        _rr(c, _white, 22, 36, 50, 44, 13);
        c.drawOval(const Rect.fromLTWH(27, 38, 40, 11), _p(_brown));
        for (final x in [38.0, 54.0]) {
          c.drawPath(
            Path()
              ..moveTo(x, 29)
              ..quadraticBezierTo(x - 6, 23, x, 18),
            _p(_white, 4),
          );
        }
      case 'bottle':
        _rr(c, _blue, 42, 14, 16, 12, 4);
        _rr(c, _white, 44, 24, 12, 12, 2);
        _rr(c, _white, 33, 32, 34, 54, 11);
        _rr(c, _blue, 33, 50, 34, 20, 0);
      case 'cone':
        _poly(c, _gold, [(32, 48), (68, 48), (50, 86)], 5);
        c.drawCircle(const Offset(50, 36), 21, _p(_white));
        _rr(c, _white, 27, 40, 46, 13, 6.5);
        c.drawCircle(const Offset(50, 14), 5, _p(_red));
      default:
        _popcorn(c);
    }
  }

  static Paint _p(Color color, [double? stroke]) => Paint()
    ..color = color
    ..style = stroke == null ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = stroke ?? 0
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static void _rr(Canvas c, Color color, double x, double y, double w, double h, double r) =>
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), _p(color));

  /// A polygon with corners softened by [round].
  static void _poly(Canvas c, Color color, List<(double, double)> pts, double round) {
    final path = Path()..addPolygon([for (final p in pts) Offset(p.$1, p.$2)], true);
    c.drawPath(path, _p(color));
    c.drawPath(path, _p(color, round));
  }

  static void _popcorn(Canvas c) {
    for (final (x, y, r) in const [(34.0, 38.0, 11.0), (66.0, 38.0, 11.0), (50.0, 27.0, 12.0), (50.0, 41.0, 11.0)]) {
      c.drawCircle(Offset(x, y), r, _p(r == 12 ? _white : _butter));
    }
    _poly(c, _white, [(27, 47), (73, 47), (66, 83), (34, 83)], 5);
    for (final (a, b) in const [(34.0, 39.0), (50.0, 50.0), (66.0, 61.0)]) {
      c.drawLine(Offset(a, 49), Offset(b, 81), _p(_red, 7));
    }
  }

  static void _cup(Canvas c) {
    c.drawPath(
      Path()
        ..moveTo(52, 30)
        ..lineTo(57, 13)
        ..lineTo(69, 11),
      _p(_blue, 5),
    );
    _poly(c, _red, [(31, 38), (69, 38), (64, 84), (36, 84)], 5);
    _poly(c, _white, [(34, 53), (66, 53), (64.5, 68), (35.5, 68)], 1);
    _rr(c, _white, 25, 29, 50, 10, 5);
  }

  @override
  bool shouldRepaint(_FoodPainter old) => old.name != name;
}

/// The hall from above: screen at the top, your seat lit, and a light that
/// walks the aisle from the door to you as the order moves.
class HallView extends StatelessWidget {
  const HallView({super.key, required this.screen, this.seat, this.progress});
  final Screen screen;
  final String? seat;

  /// 0 at the counter, 1 at the seat. Null hides the route.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: seat == null ? null : 'Map of ${screen.name} with seat $seat marked',
      child: ExcludeSemantics(
        child: AspectRatio(
          aspectRatio: 1.45,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: still ? progress ?? 0 : 0, end: progress ?? 0),
            duration: still ? Duration.zero : const Duration(milliseconds: 1100),
            curve: Curves.easeInOutCubic,
            builder: (_, t, _) => CustomPaint(
              painter: _HallPainter(screen, seat, progress == null ? null : t, context.hues),
            ),
          ),
        ),
      ),
    );
  }
}

class _HallPainter extends CustomPainter {
  _HallPainter(this.screen, this.seat, this.t, this.h);
  final Screen screen;
  final String? seat;
  final double? t;
  final Hues h;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    c.drawPath(
      Path()
        ..moveTo(w * .14, s.height * .085)
        ..quadraticBezierTo(w / 2, -s.height * .035, w * .86, s.height * .085),
      Paint()
        ..color = h.accent
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5,
    );

    final left = (screen.perRow / 2).ceil(); // The aisle runs after this seat.
    final step = w / (screen.perRow + 1.4);
    final rowStep = min(s.height * .74 / screen.rows, step * 1.5);
    final cell = min(step * .74, rowStep * .74);
    Offset at(int row, int i) {
      final x = step * (i + .5 + (i >= left ? 1.4 : 0));
      final bend = pow((x / w - .5) * 2, 2) * s.height * .05;
      return Offset(x, s.height * .2 + row * rowStep - bend + s.height * .03);
    }

    Offset? mine;
    for (var r = 0; r < screen.rows; r++) {
      for (var i = 0; i < screen.perRow; i++) {
        final p = at(r, i), me = '${Screen.rowName(r)}${i + 1}' == seat;
        if (me) {
          mine = p;
          continue;
        }
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: p, width: cell, height: cell),
            Radius.circular(cell * .36),
          ),
          Paint()..color = h.raised,
        );
      }
    }
    if (mine == null) return;

    if (t != null) {
      final aisle = step * (left + .7), between = mine.dy + rowStep / 2;
      final path = Path()
        ..moveTo(aisle, s.height)
        ..lineTo(aisle, between)
        ..lineTo(mine.dx, between);
      final line = Paint()
        ..color = h.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final m = path.computeMetrics().first;
      c.drawPath(m.extractPath(0, m.length * t!), line);
      final head = m.getTangentForOffset(m.length * t!)!.position;
      c.drawCircle(head, 6, Paint()..color = h.text);
    }
    final d = max(cell * 1.35, 15.0);
    c.drawCircle(mine, d * 1.15, Paint()..color = h.accent.withValues(alpha: .3));
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: mine, width: d, height: d),
        Radius.circular(d * .36),
      ),
      Paint()..color = h.accent,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: mine, width: d, height: d),
        Radius.circular(d * .36),
      ),
      Paint()
        ..color = h.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HallPainter o) =>
      o.t != t || o.seat != seat || o.h != h || o.screen != screen;
}
