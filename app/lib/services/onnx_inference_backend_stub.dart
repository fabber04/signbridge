class OnnxInferenceBackend {
  Future<void> initialize() async {}

  bool get isReady => false;

  String get status => 'ONNX runtime unavailable on this platform';

  Future<List<double>?> run(List<List<double>> sequence) async {
    return null;
  }

  Future<void> dispose() async {}
}

