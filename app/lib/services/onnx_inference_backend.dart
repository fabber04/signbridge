import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

class OnnxInferenceBackend {
  static const String _modelAsset = 'assets/models/signbridge_winner.onnx';

  OrtSession? _session;
  OrtSessionOptions? _options;
  bool _initialized = false;
  String _status = 'ONNX not initialized';

  bool get isReady => _session != null;

  String get status => _status;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    try {
      final data = await rootBundle.load(_modelAsset);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

      OrtEnv.instance.init(logId: 'SignBridge');
      _options = OrtSessionOptions()
        ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableBasic)
        ..setIntraOpNumThreads(2);
      _options?.appendCPUProvider(CPUFlags.useNone);

      _session = OrtSession.fromBuffer(bytes, _options!);
      _status = 'ONNX model loaded';
    } catch (error) {
      _status = 'ONNX unavailable: $error';
      _session = null;
    }
  }

  Future<List<double>?> run(List<List<double>> sequence) async {
    final session = _session;
    if (session == null || sequence.isEmpty) {
      return null;
    }

    final frameCount = sequence.length;
    final featureCount = sequence.first.length;
    final flat = Float32List(frameCount * featureCount);
    var idx = 0;
    for (final frame in sequence) {
      for (final value in frame) {
        flat[idx++] = value.toDouble();
      }
    }

    final inputTensor = OrtValueTensor.createTensorWithDataList(
      flat,
      <int>[1, frameCount, featureCount],
    );
    final runOptions = OrtRunOptions();

    try {
      final inputName = session.inputNames.first;
      final outputName = session.outputNames.first;
      final outputs = session.run(
        runOptions,
        <String, OrtValue>{inputName: inputTensor},
        <String>[outputName],
      );
      if (outputs.isEmpty || outputs.first is! OrtValueTensor) {
        return null;
      }
      final output = outputs.first as OrtValueTensor;
      final logits = _flattenNums(output.value);
      for (final out in outputs) {
        out?.release();
      }
      return logits;
    } finally {
      runOptions.release();
      inputTensor.release();
    }
  }

  List<double> _flattenNums(dynamic value) {
    if (value is num) {
      return <double>[value.toDouble()];
    }
    if (value is List) {
      final out = <double>[];
      for (final item in value) {
        out.addAll(_flattenNums(item));
      }
      return out;
    }
    return const <double>[];
  }

  Future<void> dispose() async {
    _session?.release();
    _session = null;
    _options?.release();
    _options = null;
    OrtEnv.instance.release();
  }
}

