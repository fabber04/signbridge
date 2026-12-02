import 'dart:math' as math;

class LandmarkNormalizer {
  const LandmarkNormalizer();

  static const int leftShoulderIndex = 11;
  static const int rightShoulderIndex = 12;

  /// Input points are expected as [x, y, z] triples in normalized image space.
  List<double> normalizeFrame({
    required List<List<double>> leftHand,
    required List<List<double>> rightHand,
    required List<List<double>> pose,
    required List<double> faceBlendshapes,
  }) {
    if (pose.length <= rightShoulderIndex) {
      throw ArgumentError('Pose landmarks missing shoulder points');
    }

    final center = _midpoint(
      pose[leftShoulderIndex],
      pose[rightShoulderIndex],
    );
    final scale = _distance(
      pose[leftShoulderIndex],
      pose[rightShoulderIndex],
    ).clamp(1e-6, 10.0);

    final features = <double>[];
    for (final hand in [leftHand, rightHand]) {
      if (hand.isEmpty) {
        features.addAll(List<double>.filled(21 * 3, 0));
      } else {
        _appendPoints(features, hand, center, scale);
      }
    }
    _appendPoints(features, pose, center, scale);
    features.addAll(faceBlendshapes);
    return features;
  }

  List<List<double>> withVelocity(List<List<double>> frameFeatures) {
    if (frameFeatures.isEmpty) {
      return const [];
    }
    final output = List<List<double>>.generate(
      frameFeatures.length,
      (index) => <double>[...frameFeatures[index]],
    );
    for (var i = 1; i < frameFeatures.length; i++) {
      final current = frameFeatures[i];
      final prev = frameFeatures[i - 1];
      for (var j = 0; j < current.length; j++) {
        output[i].add(current[j] - prev[j]);
      }
    }
    output.first.addAll(List<double>.filled(frameFeatures.first.length, 0.0));
    return output;
  }

  List<List<double>> padOrTrim(
    List<List<double>> sequence, {
    int targetFrames = 30,
  }) {
    if (sequence.isEmpty) {
      return const [];
    }
    final out = <List<double>>[];
    for (var i = 0; i < math.min(targetFrames, sequence.length); i++) {
      out.add(<double>[...sequence[i]]);
    }
    while (out.length < targetFrames) {
      out.add(<double>[...out.last]);
    }
    return out;
  }

  void _appendPoints(
    List<double> buffer,
    List<List<double>> points,
    List<double> center,
    double scale,
  ) {
    for (final p in points) {
      final x = (p[0] - center[0]) / scale;
      final y = (p[1] - center[1]) / scale;
      final z = (p[2] - center[2]) / scale;
      buffer..add(x)..add(y)..add(z);
    }
  }

  List<double> _midpoint(List<double> a, List<double> b) {
    return <double>[
      (a[0] + b[0]) / 2,
      (a[1] + b[1]) / 2,
      (a[2] + b[2]) / 2,
    ];
  }

  double _distance(List<double> a, List<double> b) {
    final dx = a[0] - b[0];
    final dy = a[1] - b[1];
    final dz = a[2] - b[2];
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }
}
