import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import 'art/paint_utils.dart';
import 'art/pieces.dart';
import 'art/terrain_art.dart';
import 'theme.dart';

class ResourceIcon extends StatelessWidget {
  const ResourceIcon(this.resource, {super.key, this.size = 24});
  final Resource resource;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter((c, s) => Pieces.resourceIcon(c, s.center(Offset.zero), s.width, resource)),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.draw);
  final void Function(Canvas, Size) draw;
  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);
  @override
  bool shouldRepaint(_IconPainter old) => true;
}

/// A small painted piece, for buttons and legends.
class PieceIcon extends StatelessWidget {
  const PieceIcon.path({super.key, required this.color, this.size = 28}) : kind = 0;
  const PieceIcon.hamlet({super.key, required this.color, this.size = 28}) : kind = 1;
  const PieceIcon.keep({super.key, required this.color, this.size = 28}) : kind = 2;
  final int kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter((c, s) {
      final h = s.width * 1.6;
      final p = s.center(Offset(0, s.height * 0.05));
      switch (kind) {
        case 0:
          Pieces.path(c, p + Offset(-s.width * 0.55, s.height * 0.3), p + Offset(s.width * 0.55, -s.height * 0.3), h * 0.9, color);
        case 1:
          Pieces.hamlet(c, p + Offset(0, -s.height * 0.08), h, color);
        default:
          Pieces.keep(c, p + Offset(0, -s.height * 0.02), h * 0.9, color);
      }
    }),
  );
}

/// A cost line: small resource icons in a row.
class CostRow extends StatelessWidget {
  const CostRow(this.cost, {super.key, this.size = 14});
  final ResourceBag cost;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final r in Resource.values)
        for (var i = 0; i < (cost[r] ?? 0); i++) ResourceIcon(r, size: size),
    ],
  );
}

/// A resource "card" in the player's hand.
class ResourceCard extends StatelessWidget {
  const ResourceCard({super.key, required this.resource, required this.count, this.width = 58});
  final Resource resource;
  final int count;
  final double width;

  @override
  Widget build(BuildContext context) {
    final terrain = Terrain.values.firstWhere((t) => t.produces == resource);
    final c = TerrainArt.base(terrain);
    final empty = count == 0;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: empty ? 0.45 : 1,
      child: Container(
        width: width,
        height: width * 1.12,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [lighten(c, 0.55), lighten(c, 0.25)]),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: darken(c, 0.25), width: 1.5),
          boxShadow: empty ? null : [BoxShadow(color: darken(c, 0.5).withValues(alpha: 0.35), blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: width * 0.08,
              child: ResourceIcon(resource, size: width * 0.56),
            ),
            Positioned(
              bottom: width * 0.06,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
                  child: child,
                ),
                child: Text(
                  '$count',
                  key: ValueKey(count),
                  style: TextStyle(
                    fontFamily: display,
                    fontWeight: FontWeight.w800,
                    fontSize: width * 0.32,
                    color: darken(c, 0.6),
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two dice that tumble whenever [roll] changes.
class DicePair extends StatefulWidget {
  const DicePair({super.key, required this.roll, this.size = 34});
  final (int, int)? roll;
  final double size;

  @override
  State<DicePair> createState() => _DicePairState();
}

class _DicePairState extends State<DicePair> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), value: 1);

  @override
  void didUpdateWidget(DicePair old) {
    super.didUpdateWidget(old);
    if (old.roll != widget.roll && widget.roll != null) _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.roll;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, _) {
        final t = Curves.easeOut.transform(_a.value);
        final rolling = _a.value < 0.75;
        final spin = (1 - t) * 4 * pi;
        final faces = rolling ? ((_a.value * 37).floor() % 6 + 1, (_a.value * 53).floor() % 6 + 1) : r;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 2; i++)
              Transform.translate(
                offset: Offset(0, -sin(t * pi) * widget.size * 0.4),
                child: Transform.rotate(
                  angle: i == 0 ? spin : -spin,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: CustomPaint(
                      size: Size.square(widget.size),
                      painter: _DiePainter(faces == null ? 0 : (i == 0 ? faces.$1 : faces.$2), red: i == 1),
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

class _DiePainter extends CustomPainter {
  _DiePainter(this.value, {this.red = false});
  final int value;
  final bool red;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final body = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.2));
    canvas.drawRRect(body.shift(Offset(0, s * 0.06)), softShadow(s * 0.06, alpha: 0.4));
    final base = red ? const Color(0xFFC6403A) : const Color(0xFFFFF8EA);
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          colors: [lighten(base, 0.2), darken(base, 0.08)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(body, stroke(darken(base, 0.35), s * 0.04));
    final pip = red ? const Color(0xFFFFF2E0) : Palette.ink;
    const spots = {
      1: [(0.5, 0.5)],
      2: [(0.28, 0.28), (0.72, 0.72)],
      3: [(0.26, 0.26), (0.5, 0.5), (0.74, 0.74)],
      4: [(0.28, 0.28), (0.72, 0.28), (0.28, 0.72), (0.72, 0.72)],
      5: [(0.26, 0.26), (0.74, 0.26), (0.5, 0.5), (0.26, 0.74), (0.74, 0.74)],
      6: [(0.28, 0.24), (0.72, 0.24), (0.28, 0.5), (0.72, 0.5), (0.28, 0.76), (0.72, 0.76)],
    };
    for (final (x, y) in spots[value] ?? const <(double, double)>[]) {
      canvas.drawCircle(Offset(x * s, y * s), s * 0.085, fill(pip));
    }
  }

  @override
  bool shouldRepaint(_DiePainter old) => old.value != value;
}

/// Round player badge in their color.
class PlayerDot extends StatelessWidget {
  const PlayerDot({super.key, required this.color, this.size = 22, this.child});
  final Color color;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(center: const Alignment(-0.4, -0.5), colors: [lighten(color, 0.35), color, darken(color, 0.25)]),
      border: Border.all(color: darken(color, 0.45), width: 1.5),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1.5))],
    ),
    child: child,
  );
}

/// Parchment panel used for sheets and the control bar.
BoxDecoration parchmentPanel({BorderRadius? radius}) => BoxDecoration(
  gradient: const LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Palette.parchment, Palette.parchmentDark],
  ),
  borderRadius: radius ?? BorderRadius.circular(24),
  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, -4))],
);
