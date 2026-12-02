import 'dart:math';

import 'heuristic_sign_classifier.dart';
import 'onnx_inference_backend_stub.dart'
    if (dart.library.io) 'onnx_inference_backend.dart';

import '../models/sign_models.dart';

class SignInferenceService {
  SignInferenceService({
    this.uncertaintyThreshold = 0.65,
  });

  final double uncertaintyThreshold;
  final OnnxInferenceBackend _onnx = OnnxInferenceBackend();
  final HeuristicSignClassifier _heuristic = const HeuristicSignClassifier();

  bool _ready = false;
  String _status = 'Inference not initialized';

  // Output order used by the reception model training pipeline.
  static const List<String> glosses = HeuristicSignClassifier.glossIds;

  Future<void> initialize() async {
    await _onnx.initialize();
    _ready = true;
    if (_onnx.isReady) {
      _status = _onnx.status;
    } else {
      _status =
          'Heuristic Path A active (${_onnx.status}). Train ONNX for production.';
    }
  }

  /// Always true after initialize — Path A must work without ONNX.
  bool get isReady => _ready;

  String get backendStatus => _status;

  bool get usingOnnx => _onnx.isReady;

  Future<RecognitionUiState> inferTopCandidates(
    List<List<double>> normalizedSequence, {
    required UiLanguage language,
  }) async {
    if (normalizedSequence.isEmpty) {
      return const RecognitionUiState(
        candidates: <TopCandidate>[],
        isUncertain: true,
      );
    }

    final logits = await _onnx.run(normalizedSequence);
    if (logits != null &&
        logits.length == glosses.length &&
        logits.every((value) => value.isFinite)) {
      final probabilities = _softmax(logits);
      final ranked = <TopCandidate>[];
      for (var i = 0; i < glosses.length; i++) {
        ranked.add(
          TopCandidate(
            glossId: glosses[i],
            score: probabilities[i],
            displayText: HeuristicSignClassifier.displayTextForGloss(
              glosses[i],
              language,
            ),
          ),
        );
      }
      ranked.sort((a, b) => b.score.compareTo(a.score));
      final top3 = ranked.take(3).toList();
      return RecognitionUiState(
        candidates: top3,
        isUncertain: top3.first.score < uncertaintyThreshold,
      );
    }

    return _heuristic.classify(
      normalizedSequence,
      language: language,
      uncertaintyThreshold: 0.55,
    );
  }

  RecognitionUiState simulateGloss(
    String glossId, {
    required UiLanguage language,
  }) {
    return _heuristic.simulate(glossId, language: language);
  }

  List<double> _softmax(List<double> logits) {
    final maxLogit = logits.reduce(max);
    final exps = logits.map((x) => exp(x - maxLogit)).toList();
    final sumExp = exps.fold<double>(0.0, (a, b) => a + b);
    if (sumExp == 0) {
      return List<double>.filled(logits.length, 0.0);
    }
    return exps.map((x) => x / sumExp).toList();
  }

  Future<void> dispose() async {
    await _onnx.dispose();
  }
}
