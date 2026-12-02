import 'dart:math' as math;

import '../models/sign_models.dart';

/// Motion-feature fallback used when ONNX is missing.
///
/// This is intentionally a reception-desk *demo* classifier: it maps coarse
/// two-hand motion patterns onto the four MVP glosses so Path A stays usable
/// without a trained model. It is not a substitute for ZSL partner data.
class HeuristicSignClassifier {
  const HeuristicSignClassifier();

  static const List<String> glossIds = <String>[
    'zsl_greeting_hello',
    'zsl_help_request',
    'zsl_need_interpreter',
    'zsl_wait_moment',
  ];

  RecognitionUiState classify(
    List<List<double>> sequence, {
    required UiLanguage language,
    double uncertaintyThreshold = 0.55,
  }) {
    if (sequence.length < 8) {
      return const RecognitionUiState(
        candidates: <TopCandidate>[],
        isUncertain: true,
      );
    }

    final features = _extract(sequence);
    final scores = <String, double>{
      'zsl_greeting_hello': _scoreHello(features),
      'zsl_help_request': _scoreHelp(features),
      'zsl_need_interpreter': _scoreInterpreter(features),
      'zsl_wait_moment': _scoreWait(features),
    };

    final ranked = scores.entries
        .map(
          (entry) => TopCandidate(
            glossId: entry.key,
            score: entry.value,
            displayText: displayTextForGloss(entry.key, language),
          ),
        )
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final top3 = ranked.take(3).toList();
    return RecognitionUiState(
      candidates: top3,
      isUncertain: top3.isEmpty || top3.first.score < uncertaintyThreshold,
    );
  }

  RecognitionUiState simulate(
    String glossId, {
    required UiLanguage language,
  }) {
    final others = glossIds.where((id) => id != glossId).toList();
    final candidates = <TopCandidate>[
      TopCandidate(
        glossId: glossId,
        score: 0.91,
        displayText: displayTextForGloss(glossId, language),
      ),
      TopCandidate(
        glossId: others[0],
        score: 0.06,
        displayText: displayTextForGloss(others[0], language),
      ),
      TopCandidate(
        glossId: others[1],
        score: 0.03,
        displayText: displayTextForGloss(others[1], language),
      ),
    ];
    return RecognitionUiState(candidates: candidates, isUncertain: false);
  }

  static String displayTextForGloss(String gloss, UiLanguage language) {
    switch (gloss) {
      case 'zsl_help_request':
        return switch (language) {
          UiLanguage.english => 'Please help me.',
          UiLanguage.shona => 'Ndibatsireiwo.',
          UiLanguage.ndebele => 'Ngicela uncedo.',
        };
      case 'zsl_need_interpreter':
        return switch (language) {
          UiLanguage.english => 'I need a sign language interpreter.',
          UiLanguage.shona => 'Ndinoda muturikiri wechiratidzo.',
          UiLanguage.ndebele => 'Ngidinga umhumushi wolimi lwezandla.',
        };
      case 'zsl_wait_moment':
        return switch (language) {
          UiLanguage.english => 'Please wait a moment.',
          UiLanguage.shona => 'Mirai zvishoma ndapota.',
          UiLanguage.ndebele => 'Ngicela ulinde kancane.',
        };
      case 'zsl_greeting_hello':
      default:
        return switch (language) {
          UiLanguage.english => 'Hello.',
          UiLanguage.shona => 'Mhoro.',
          UiLanguage.ndebele => 'Sawubona.',
        };
    }
  }

  _MotionFeatures _extract(List<List<double>> sequence) {
    // Frame layout without velocity: left21*3 + right21*3 + pose33*3 + 52
    const leftPalm = 9 * 3; // landmark 9 approx palm center
    const rightPalm = (21 * 3) + (9 * 3);
    const leftWrist = 0;
    const rightWrist = 21 * 3;

    final leftYs = <double>[];
    final rightYs = <double>[];
    final leftXs = <double>[];
    final rightXs = <double>[];
    final spreads = <double>[];

    for (final frame in sequence) {
      if (frame.length < rightPalm + 3) {
        continue;
      }
      leftYs.add(frame[leftPalm + 1]);
      rightYs.add(frame[rightPalm + 1]);
      leftXs.add(frame[leftPalm]);
      rightXs.add(frame[rightPalm]);
      final lx = frame[leftWrist];
      final ly = frame[leftWrist + 1];
      final rx = frame[rightWrist];
      final ry = frame[rightWrist + 1];
      spreads.add(math.sqrt(math.pow(lx - rx, 2) + math.pow(ly - ry, 2)));
    }

    if (leftYs.isEmpty) {
      return const _MotionFeatures(
        rightLift: 0,
        leftLift: 0,
        rightWave: 0,
        bothRaised: 0,
        symmetry: 0,
        approach: 0,
        holdStill: 0,
        activity: 0,
      );
    }

    final rightLift = _range(rightYs);
    final leftLift = _range(leftYs);
    final rightWave = _range(rightXs);
    final meanRightY = _mean(rightYs);
    final meanLeftY = _mean(leftYs);
    final bothRaised = ((-meanRightY) + (-meanLeftY)) / 2.0;
    final symmetry = 1.0 - (_meanDiff(leftYs, rightYs) / (1.0 + rightLift + leftLift));
    final approach = _range(spreads) > 0
        ? ((_first(spreads) - _last(spreads)) / (_range(spreads) + 1e-6))
        : 0.0;
    final holdStill = 1.0 / (1.0 + _range(leftYs) + _range(rightYs) + _range(leftXs) + _range(rightXs));
    final activity = rightLift + leftLift + rightWave;

    return _MotionFeatures(
      rightLift: rightLift,
      leftLift: leftLift,
      rightWave: rightWave,
      bothRaised: bothRaised.clamp(-2.0, 2.0),
      symmetry: symmetry.clamp(0.0, 1.0),
      approach: approach.clamp(-1.0, 1.0),
      holdStill: holdStill.clamp(0.0, 1.0),
      activity: activity,
    );
  }

  double _scoreHello(_MotionFeatures f) {
    // One dominant hand raised + lateral wave.
    return _clamp01(0.25 * f.rightLift + 0.45 * f.rightWave + 0.15 * (1 - f.symmetry) + 0.1 * f.activity);
  }

  double _scoreHelp(_MotionFeatures f) {
    // Both hands rise together and move toward center.
    return _clamp01(0.35 * f.bothRaised.abs() + 0.25 * f.symmetry + 0.3 * f.approach.clamp(0, 1) + 0.1 * f.leftLift);
  }

  double _scoreInterpreter(_MotionFeatures f) {
    // Alternating / asymmetric two-hand activity around chest height.
    return _clamp01(0.35 * f.activity + 0.3 * (1 - f.symmetry) + 0.2 * f.leftLift + 0.15 * f.rightLift);
  }

  double _scoreWait(_MotionFeatures f) {
    // Palms forward-ish held relatively still after a small raise.
    return _clamp01(0.45 * f.holdStill + 0.25 * f.bothRaised.clamp(0, 1) + 0.2 * f.symmetry + 0.1 * (1 - f.rightWave));
  }

  double _range(List<double> values) {
    if (values.isEmpty) {
      return 0;
    }
    return values.reduce(math.max) - values.reduce(math.min);
  }

  double _mean(List<double> values) {
    if (values.isEmpty) {
      return 0;
    }
    return values.reduce((a, b) => a + b) / values.length;
  }

  double _meanDiff(List<double> a, List<double> b) {
    final n = math.min(a.length, b.length);
    if (n == 0) {
      return 0;
    }
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / n;
  }

  double _first(List<double> values) => values.first;

  double _last(List<double> values) => values.last;

  double _clamp01(double value) => value.clamp(0.0, 0.99);
}

class _MotionFeatures {
  const _MotionFeatures({
    required this.rightLift,
    required this.leftLift,
    required this.rightWave,
    required this.bothRaised,
    required this.symmetry,
    required this.approach,
    required this.holdStill,
    required this.activity,
  });

  final double rightLift;
  final double leftLift;
  final double rightWave;
  final double bothRaised;
  final double symmetry;
  final double approach;
  final double holdStill;
  final double activity;
}
