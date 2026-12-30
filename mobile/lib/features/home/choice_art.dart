import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The drawing on each home panel. [t] runs from 0 (resting) to 1 (pointed at).
enum ChoiceArt { match, seats, applicants }

class ChoiceArtPainter extends CustomPainter {
  const ChoiceArtPainter(this.art, this.color, this.t);

  final ChoiceArt art;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => switch (art) {
    ChoiceArt.match => _match(canvas, size),
    ChoiceArt.seats => _seats(canvas, size),
    ChoiceArt.applicants => _applicants(canvas, size),
  };

  /// A profile match closing in: three rings that fill.
  void _match(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    for (final (i, share) in const [0.88, 0.7, 0.52].indexed) {
      final radius = r * (0.92 - i * 0.25);
      final rect = Rect.fromCircle(center: c, radius: radius);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * 0.12;
      canvas.drawArc(rect, 0, math.pi * 2, false, line..color = Colors.white.withValues(alpha: 0.07));
      canvas.drawArc(
        rect,
        -math.pi / 2 + (1 - t) * (0.6 + i * 0.5),
        math.pi * 2 * share * (0.45 + 0.55 * t),
        false,
        line..color = color.withValues(alpha: (0.45 + 0.55 * t) * (1 - i * 0.22)),
      );
    }
    canvas.drawCircle(c, r * (0.10 + 0.05 * t), Paint()..color = color);
  }

  /// Seats at a drive filling up, with one that is yours.
  void _seats(Canvas canvas, Size s) {
    const cols = 6, rows = 6, mine = 21;
    final cell = s.shortestSide / cols;
    for (var i = 0; i < cols * rows; i++) {
      final x = i % cols, y = i ~/ cols;
      final fill = ((0.35 + t * 1.1) * (cols + rows) - (x + y)).clamp(0.0, 1.0);
      final isMine = i == mine;
      final side = cell * (isMine ? 0.62 + 0.24 * t : 0.56);
      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset((x + 0.5) * cell, (y + 0.5) * cell), width: side, height: side),
        Radius.circular(side * 0.32),
      );
      canvas.drawRRect(
        box,
        Paint()
          ..color = isMine
              ? Colors.white
              : Color.lerp(Colors.white.withValues(alpha: 0.08), color.withValues(alpha: 0.72), fill)!,
      );
    }
  }

  /// Applicants fanning out, best match in front.
  void _applicants(Canvas canvas, Size s) {
    final w = s.width * 0.62, h = s.height * 0.80;
    for (var i = 2; i >= 0; i--) {
      canvas.save();
      canvas.translate(s.width * 0.5, s.height * 0.98);
      canvas.rotate((i - 0.8) * (0.07 + 0.17 * t));
      final card = RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2, -h, w, h), Radius.circular(w * 0.12));
      canvas.drawRRect(
        card,
        Paint()..color = Color.lerp(const Color(0xFF16202C), color, i == 0 ? 0.95 : 0.42 - i * 0.12)!,
      );
      final ink = Paint()
        ..color = (i == 0 ? const Color(0xFF1B0F0A) : Colors.white).withValues(alpha: i == 0 ? 0.75 : 0.25);
      canvas.drawCircle(Offset(-w * 0.24, -h * 0.78), w * 0.12, ink);
      for (final (n, len) in const [0.64, 0.5, 0.58].indexed) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-w * 0.36, -h * (0.55 - n * 0.14), w * len, h * 0.05),
            const Radius.circular(9),
          ),
          ink,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ChoiceArtPainter old) => old.t != t || old.color != color || old.art != art;
}
