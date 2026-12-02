import 'package:mediapipe_vision/mediapipe_vision.dart';

class HolisticFrame {
  const HolisticFrame({
    required this.leftHand,
    required this.rightHand,
    required this.pose,
    required this.faceBlendshapes,
  });

  final List<List<double>> leftHand;
  final List<List<double>> rightHand;
  final List<List<double>> pose;
  final List<double> faceBlendshapes;
}

class MediapipeHolisticService {
  MediapipeHolisticService();

  HolisticLandmarker? _task;

  Future<void> initialize() async {
    _task ??= await HolisticLandmarker.create(
      HolisticLandmarkerOptions(
        model: VisionModels.holisticLandmarker,
      ),
    );
  }

  Future<HolisticFrame?> detect(VisionImage image) async {
    final task = _task;
    if (task == null) {
      throw StateError('Call initialize() before detect()');
    }
    final result = await task.detect(image);
    final pose = _toTriples(result.poseLandmarks);
    if (pose.length != 33) {
      return null;
    }

    final left = _toTriples(result.leftHandLandmarks);
    final right = _toTriples(result.rightHandLandmarks);
    if ((left.isEmpty && right.isEmpty) ||
        (left.isNotEmpty && left.length != 21) ||
        (right.isNotEmpty && right.length != 21)) {
      return null;
    }

    return HolisticFrame(
      leftHand: left,
      rightHand: right,
      pose: pose,
      faceBlendshapes: _blendshapeScores(result.faceBlendshapes),
    );
  }

  Future<void> dispose() async {
    if (_task != null) {
      await _task!.dispose();
      _task = null;
    }
  }

  List<List<double>> _toTriples(List<dynamic> input) {
    return input
        .map(
          (dynamic point) => <double>[
            (point.x as num).toDouble(),
            (point.y as num).toDouble(),
            ((point.z ?? 0.0) as num).toDouble(),
          ],
        )
        .toList();
  }

  List<double> _blendshapeScores(dynamic blendshapes) {
    if (blendshapes == null || blendshapes.isEmpty) {
      return List<double>.filled(52, 0.0);
    }
    final scores = <double>[];
    final first = blendshapes.first;
    if (first is List) {
      for (final dynamic category in first) {
        scores.add(((category.score ?? 0.0) as num).toDouble());
      }
    } else if (first.categories != null) {
      for (final dynamic category in first.categories) {
        scores.add(((category.score ?? 0.0) as num).toDouble());
      }
    }
    while (scores.length < 52) {
      scores.add(0.0);
    }
    return scores.take(52).toList();
  }
}
