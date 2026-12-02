import 'dart:math' as math;

import 'package:flutter/material.dart';

class AvatarPreview extends StatefulWidget {
  const AvatarPreview({
    required this.intent,
    required this.phrase,
    this.autoPlay = true,
    this.placeholderNote =
        'Animated ZSL placeholder · replace with reviewed signer video',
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
    duration: const Duration(milliseconds: 1800),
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
    if (oldWidget.intent != widget.intent || oldWidget.phrase != widget.phrase) {
      _motion.forward(from: 0);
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
              child: SizedBox(
                width: 220,
                height: 180,
                child: CustomPaint(
                  painter: _AvatarPainter(_motion, widget.intent, colors),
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

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 220, size.height / 180);
    final fill = Paint()..isAntiAlias = true;
    fill.color = colors.primaryContainer;
    canvas.drawCircle(const Offset(110, 90), 82, fill);
    fill.color = colors.primary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(77, 86, 66, 71), const Radius.circular(20)),
      fill,
    );

    final t = motion.value;
    final lift = math.sin(math.pi * t);
    final wave = math.sin(6 * math.pi * t);
    final (left, right) = switch (intent) {
      'GREETING' => (
          const Offset(72, 148),
          Offset(150 + 19 * wave * lift, 148 - 100 * lift)
        ),
      'REQUEST_HELP' => (
          Offset(72 + 28 * lift, 148 - 36 * lift),
          Offset(148 - 22 * lift, 148 - 55 * lift)
        ),
      'NEED_INTERPRETER' => (
          Offset(72 + 20 * lift, 148 - (45 + 14 * wave) * lift),
          Offset(148 - 20 * lift, 148 - (45 - 14 * wave) * lift)
        ),
      _ => (
          Offset(72 - 20 * lift, 148 - 56 * lift),
          Offset(148 + 20 * lift, 148 - 56 * lift)
        ),
    };
    _arm(canvas, const Offset(80, 99), Offset(60, 124 - 16 * lift), left);
    _arm(canvas, const Offset(140, 99), Offset(160, 124 - 22 * lift), right);

    fill.color = colors.tertiaryContainer;
    canvas.drawCircle(const Offset(110, 58), 25, fill);
    fill.color = colors.onTertiaryContainer;
    canvas.drawCircle(const Offset(102, 56), 2.2, fill);
    canvas.drawCircle(const Offset(118, 56), 2.2, fill);
    canvas.drawArc(
      const Rect.fromLTWH(104, 61, 12, 9),
      0,
      math.pi,
      false,
      fill
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.restore();
  }

  void _arm(Canvas canvas, Offset shoulder, Offset elbow, Offset hand) {
    final paint = Paint()
      ..color = colors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(shoulder.dx, shoulder.dy)
      ..lineTo(elbow.dx, elbow.dy)
      ..lineTo(hand.dx, hand.dy);
    canvas.drawPath(path, paint);
    canvas.drawCircle(
        hand,
        9,
        paint
          ..color = colors.tertiaryContainer
          ..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.intent != intent ||
      oldDelegate.colors != colors;
}
