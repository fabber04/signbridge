import 'dart:math' as math;

import 'package:flutter/material.dart';

class AvatarPreview extends StatefulWidget {
  const AvatarPreview({
    required this.intent,
    required this.phrase,
    this.autoPlay = true,
    this.placeholderNote =
        'Avatar motion preview · Zimbabwean Sign Language review pending',
    super.key,
  });

  final String intent;
  final String phrase;
  final bool autoPlay;
  final String placeholderNote;

  @override
  State<AvatarPreview> createState() => _AvatarPreviewState();
}

class _AvatarPreviewState extends State<AvatarPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.autoPlay) {
      _motion.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AvatarPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.intent != widget.intent ||
        oldWidget.phrase != widget.phrase ||
        oldWidget.autoPlay != widget.autoPlay) {
      _motion.reset();
      if (widget.autoPlay) {
        _motion.repeat();
      }
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.phrase, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              widget.placeholderNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 416),
                child: AspectRatio(
                  aspectRatio: 360 / 252,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _AvatarPainter(_motion, widget.intent, colors),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () {
                _motion.forward(from: 0);
                if (widget.autoPlay) {
                  _motion.repeat();
                }
              },
              icon: const Icon(Icons.play_arrow),
              label: const Text('Replay sign motion'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.motion, this.intent, this.colors)
      : super(repaint: motion);

  final Animation<double> motion;
  final String intent;
  final ColorScheme colors;

  static const _skin = Color(0xFFAA694B);
  static const _skinLight = Color(0xFFD69771);
  static const _skinDark = Color(0xFF754430);
  static const _hair = Color(0xFF29202A);
  static const _shirt = Color(0xFF225C61);
  static const _shirtLight = Color(0xFF44858A);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 252);
    const stage = Rect.fromLTWH(0, 0, 360, 252);
    canvas.clipRRect(RRect.fromRectAndRadius(stage, const Radius.circular(18)));
    canvas.drawRect(
      stage,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primaryContainer,
            colors.surfaceContainerLow,
            colors.secondaryContainer
          ],
        ).createShader(stage),
    );
    final ring = Paint()
      ..color = colors.onPrimaryContainer.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(const Offset(180, 117), 88, ring);
    canvas.drawCircle(const Offset(180, 117), 100, ring);
    canvas.drawOval(
      const Rect.fromLTWH(96, 231, 168, 15),
      Paint()..color = colors.shadow.withValues(alpha: 0.13),
    );

    final t = motion.value;
    final lift = Curves.easeInOutCubic.transform((t / 0.25).clamp(0.0, 1.0)) *
        Curves.easeInOutCubic.transform(((1 - t) / 0.29).clamp(0.0, 1.0));
    final sweep = math.sin((t - 0.24) * 4 * math.pi);
    final nod = 3 * math.sin(t * 2 * math.pi) * lift;
    final (
      leftWrist,
      rightWrist,
      leftAngle,
      rightAngle,
      leftCurl,
      rightCurl,
    ) = switch (intent) {
      'GREETING' => (
          const Offset(119, 223),
          Offset(267 + 12 * sweep, 97),
          -0.25,
          0.20 + 0.36 * sweep,
          0.65,
          0.05,
        ),
      'REQUEST_HELP' => (
          const Offset(167, 165),
          const Offset(195, 144),
          -1.05,
          0.84,
          0.10,
          0.72,
        ),
      'NEED_INTERPRETER' => (
          Offset(145, 155 + 13 * sweep),
          Offset(215, 154 - 13 * sweep),
          -0.48 + 0.25 * sweep,
          0.48 - 0.25 * sweep,
          0.44,
          0.44,
        ),
      _ => (
          Offset(126 - 6 * sweep, 143),
          Offset(234 + 6 * sweep, 143),
          -0.35,
          0.35,
          0.10,
          0.10,
        ),
    };

    _torso(canvas);
    _head(canvas, t, nod, lift);
    _arm(
      canvas,
      const Offset(134, 150),
      const Offset(102, 207),
      Offset.lerp(const Offset(116, 219), leftWrist, lift)!,
      math.pi - (math.pi - leftAngle) * lift,
      0.6 + (leftCurl - 0.6) * lift,
      -1,
    );
    _arm(
      canvas,
      const Offset(226, 150),
      const Offset(258, 207),
      Offset.lerp(const Offset(244, 219), rightWrist, lift)!,
      -math.pi + (rightAngle + math.pi) * lift,
      0.6 + (rightCurl - 0.6) * lift,
      1,
    );
    canvas.restore();
  }

  void _torso(Canvas canvas) {
    final body = Path()
      ..moveTo(111, 233)
      ..lineTo(119, 164)
      ..cubicTo(120, 143, 145, 133, 161, 130)
      ..lineTo(199, 130)
      ..cubicTo(215, 133, 240, 143, 241, 164)
      ..lineTo(249, 233)
      ..quadraticBezierTo(180, 250, 111, 233)
      ..close();
    canvas.drawPath(
        body,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_shirtLight, _shirt, Color(0xFF163D48)],
          ).createShader(const Rect.fromLTWH(111, 130, 138, 110)));
    canvas.drawOval(const Rect.fromLTWH(155, 125, 50, 33),
        Paint()..color = const Color(0xFF153E46));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(165, 108, 30, 42), const Radius.circular(12)),
      Paint()..color = _skinDark,
    );
    canvas.drawPath(
      Path()
        ..moveTo(171, 132)
        ..quadraticBezierTo(179, 142, 189, 139),
      Paint()
        ..color = _skin
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  void _head(Canvas canvas, double t, double nod, double lift) {
    canvas.save();
    canvas.translate(180, 88 + nod);
    canvas.rotate(0.035 * math.sin(2 * math.pi * t) * lift);
    final fill = Paint();
    fill.color = _skinDark;
    canvas.drawOval(const Rect.fromLTWH(-34, -1, 13, 22), fill);
    canvas.drawOval(const Rect.fromLTWH(21, -1, 13, 22), fill);
    final face = Path()
      ..moveTo(-27, -14)
      ..cubicTo(-26, -42, 25, -44, 28, -14)
      ..lineTo(26, 13)
      ..cubicTo(23, 33, 10, 42, 0, 43)
      ..cubicTo(-10, 42, -23, 33, -26, 13)
      ..close();
    canvas.drawPath(
        face,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_skinLight, _skin, _skinDark],
            stops: [0, 0.65, 1],
          ).createShader(const Rect.fromLTWH(-28, -42, 56, 85)));
    final hair = Path()
      ..moveTo(-28, 3)
      ..cubicTo(-32, -7, -36, -23, -31, -34)
      ..cubicTo(-26, -50, -7, -53, 8, -48)
      ..cubicTo(27, -51, 37, -35, 32, -14)
      ..lineTo(26, 4)
      ..lineTo(23, -21)
      ..cubicTo(10, -19, 1, -18, -10, -28)
      ..cubicTo(-14, -21, -21, -18, -23, -16)
      ..close();
    canvas.drawPath(hair, fill..color = _hair);
    canvas.drawPath(
      Path()
        ..moveTo(-25, -34)
        ..quadraticBezierTo(-13, -47, 13, -42),
      Paint()
        ..color = const Color(0xFF4B3945)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    final blink =
        math.max(0.15, 1 - 0.90 * math.exp(-math.pow((t - 0.55) / 0.028, 2)));
    for (final side in [-1, 1]) {
      final x = 11.5 * side;
      canvas.drawPath(
        Path()
          ..moveTo(x - 6, -9 - 2 * lift)
          ..quadraticBezierTo(x, -13 - 2 * lift, x + 6, -9 - 2 * lift),
        Paint()
          ..color = _hair
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x, -1), width: 11, height: 5.5 * blink),
          fill..color = const Color(0xFFFFECE1));
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x + 0.5, -1), width: 4.3, height: 5 * blink),
          fill..color = _hair);
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 2)
        ..quadraticBezierTo(-3, 10, 2, 10),
      Paint()
        ..color = _skinDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    final smile = intent == 'GREETING' ? 8.0 * lift : 3.0 * lift;
    canvas.drawPath(
      Path()
        ..moveTo(-8, 19)
        ..quadraticBezierTo(0, 22 + smile, 8, 19),
      Paint()
        ..color = const Color(0xFF673B3B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _arm(Canvas canvas, Offset shoulder, Offset restElbow, Offset wrist,
      double angle, double curl, int side) {
    final elbow = Offset(restElbow.dx, math.min(restElbow.dy, wrist.dy + 55));
    final sleeve = Paint()
      ..color = _shirt
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 26;
    canvas.drawLine(shoulder, elbow, sleeve);
    canvas.drawLine(
        Offset.lerp(shoulder, elbow, 0.12)!,
        Offset.lerp(shoulder, elbow, 0.82)!,
        Paint()
          ..color = _shirtLight
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3);
    final forearm = Paint()
      ..shader = LinearGradient(colors: [_skinDark, _skinLight])
          .createShader(Rect.fromPoints(elbow, wrist).inflate(1))
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(elbow, wrist, forearm);
    _hand(canvas, wrist, angle, curl, side);
  }

  void _hand(Canvas canvas, Offset wrist, double angle, double curl, int side) {
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(angle);
    canvas.scale(side.toDouble(), 1);
    final outline = Paint()
      ..color = _skinDark
      ..strokeWidth = 6.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final skin = Paint()
      ..color = _skinLight
      ..strokeWidth = 4.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (x, length) in [
      (-7.0, 10.0),
      (-2.4, 15.0),
      (2.4, 16.0),
      (7.0, 13.0)
    ]) {
      final finger = Path()
        ..moveTo(x, -13)
        ..quadraticBezierTo(x * 1.18, -14 - length * 0.72,
            x * (1.24 - 0.25 * curl), -14 - length * (1 - 0.62 * curl));
      canvas.drawPath(finger, outline);
      canvas.drawPath(finger, skin);
    }
    final thumb = Path()
      ..moveTo(7, -6)
      ..quadraticBezierTo(13, -7, 14 - 3 * curl, -13);
    canvas.drawPath(thumb, outline);
    canvas.drawPath(thumb, skin);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(-9, -17, 18, 21), const Radius.circular(7)),
      Paint()..color = _skinDark,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(-8, -17, 16, 20), const Radius.circular(6)),
      Paint()
        ..shader = const LinearGradient(colors: [_skin, _skinLight])
            .createShader(const Rect.fromLTWH(-8, -17, 16, 20)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.intent != intent ||
      oldDelegate.colors != colors;
}
