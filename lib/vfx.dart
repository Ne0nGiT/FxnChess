import 'dart:math';
import 'package:flutter/material.dart';
import 'skins.dart';

const vfxList = [
  (id: 'v_none', name: 'Tắt hiệu ứng', price: 0),
  (id: 'v_launch', name: 'Phóng & nện', price: 0),
  (id: 'v_bolt', name: 'Sét đánh', price: 3000),
  (id: 'v_hole', name: 'Hố đen', price: 6000),
];

double _part(double t, double a, double b, [Curve curve = Curves.linear]) =>
    curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

/// Checkmate animation. Uses only transforms and opacity to stay cheap on weak GPUs.
class MateVfx extends StatelessWidget {
  const MateVfx({
    required this.id,
    required this.size,
    required this.from,
    required this.to,
    required this.attacker,
    required this.king,
    super.key,
  });
  final String id, attacker, king;
  final double size;
  final Offset from, to;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 2400),
          builder: (_, t, __) => Stack(clipBehavior: Clip.none, children: _frame(t)),
        ),
      );

  Widget _box(Offset at, double side, Widget child) => Positioned(
      left: at.dx + (size - side) / 2,
      top: at.dy + (size - side) / 2,
      width: side,
      height: side,
      child: child);

  Widget _piece(String p, Offset at, {double scale = 1, double turns = 0, double opacity = 1}) =>
      _box(
        at,
        size,
        Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: turns * 2 * pi,
            child: Transform.scale(scale: scale, child: Center(child: pieceText(p, size * .76))),
          ),
        ),
      );

  List<Widget> _frame(double t) {
    switch (id) {
      case 'v_bolt':
        final fall = _part(t, .5, 1, Curves.easeInQuad);
        return [
          _piece(attacker, from, scale: 1 + .8 * sin(pi * _part(t, 0, .5))),
          _piece(king, to + Offset(0, fall * size * 6), turns: fall / 2, opacity: 1 - _part(t, .8, 1)),
          if (t > .35 && t < .75)
            _box(to - Offset(0, size), size * 3,
                FittedBox(child: Icon(Icons.bolt, color: Color(t < .55 ? 0xFFFFE135 : 0x88FFE135)))),
        ];
      case 'v_hole':
        final open = _part(t, 0, .3, Curves.easeOut), pull = _part(t, .3, .8, Curves.easeInCubic);
        return [
          _box(
            to,
            size * 2.2,
            Transform.scale(
              scale: open * (1 - _part(t, .8, 1)),
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                      colors: [Colors.black, Color(0xFF3A1670), Color(0x003A1670)]),
                ),
              ),
            ),
          ),
          _piece(king, to, scale: 1 - pull, turns: pull * 4),
          _piece(attacker, Offset.lerp(from, to, _part(t, .75, 1, Curves.easeOutBack))!,
              scale: 1 + .5 * sin(pi * open)),
        ];
      default: // grow, launch, slam, knock the king off the board
        final grow = _part(t, 0, .25, Curves.easeOutBack);
        final up = _part(t, .25, .45, Curves.easeInBack);
        final down = _part(t, .5, .65, Curves.easeInQuart);
        final hit = _part(t, .65, 1, Curves.easeOut);
        final ring = _part(t, .65, .85);
        final high = Offset(0, -size * 9), away = to.dx >= from.dx ? 1.0 : -1.0;
        return [
          _piece(
            king,
            to + Offset(away * size * 7 * hit, -size * 4 * sin(pi * hit * .8)),
            scale: 1 + hit,
            turns: away * hit * 2,
            opacity: 1 - _part(t, .85, 1),
          ),
          if (ring > 0 && ring < 1)
            _box(
              to,
              size * (1 + 3 * ring),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Color.fromRGBO(255, 255, 255, 1 - ring), width: size * .15),
                ),
              ),
            ),
          _piece(
            attacker,
            t < .5 ? from + high * up : to + high * (1 - down),
            scale: t < .5 ? 1 + 1.6 * grow : (t < .65 ? 2.6 - 1.4 * down : 1.2 - .2 * hit),
          ),
        ];
    }
  }
}
