Place the exported ONNX model here as:

- `signbridge_winner.onnx`

The app will attempt to load it on startup for real sign inference. If the
model is missing, the UI falls back to the heuristic recognizer and still
supports end-to-end interaction testing.

