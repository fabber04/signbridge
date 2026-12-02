# SignBridge ZSL recognition

The reception model takes a float32 tensor shaped `[1, 30, 554]` and returns four logits in the label order below. Each training sample is one isolated sign with documented consent for training and evaluation. Follow the [dataset protocol](../docs/dataset-protocol.md).

| Label | Gloss ID |
| --- | --- |
| `0` | `zsl_greeting_hello` |
| `1` | `zsl_help_request` |
| `2` | `zsl_need_interpreter` |
| `3` | `zsl_wait_moment` |

## Prepare samples

Use the same MediaPipe Holistic landmark output as the app. In each frame, use 21 left-hand points, 21 right-hand points, all 33 pose points and 52 face blendshape scores, in MediaPipe order. The current app skips frames if either hand is missing and fills absent blendshape scores with zeros. Pass pose points 11 and 12 to `normalize_frame` as the shoulders. Use `stack_sequence` to repeat the last frame when padding and append first differences. Save each `[30, 554]` array as a float32 `.npy` file.

For an annotated video segment, install `mediapipe` with its OpenCV dependency and use Google's [Holistic Landmarker bundle](https://developers.google.com/edge/mediapipe/solutions/vision/holistic_landmarker#models). Run the extraction tool from `ml` with the start and duration of the isolated sign in seconds.

```powershell
python extract_landmarks.py --video recording.mp4 --model holistic_landmarker.task --start 4.2 --duration 1.5 --out data/features/s001.npy
```

To prepare a collection in one pass, create an annotations JSON file with one row per reviewed segment. Video paths are relative to the annotations file. Include only segments cleared for training and evaluation.

```json
[
  {
    "sample_id": "s001",
    "signer_id": "signer_a",
    "gloss_id": "zsl_greeting_hello",
    "video": "recordings/session-a.mp4",
    "start": 4.2,
    "duration": 1.5
  }
]
```

```powershell
python prepare_dataset.py --annotations annotations.json --model holistic_landmarker.task --output data
```

Choose a new output directory. The tool writes the entire dataset only after every segment converts successfully.

If you already have feature files, you can create `ml/data/manifest.json` directly. Feature paths are relative to the manifest. Use pseudonymous signer IDs and collect examples of all four signs for each signer so training and validation both cover every class.

```json
[
  {
    "sample_id": "s001",
    "signer_id": "signer_a",
    "label": 0,
    "feature_path": "features/s001.npy"
  }
]
```

## Train and export

Run these commands from `ml` in a Python environment with the project dependencies installed.

```powershell
python -m pip install -r requirements.txt
python train.py --manifest data/manifest.json --outdir artifacts
python export_onnx.py --report artifacts/training_report.json
```

Training defaults to the BiLSTM and selects the checkpoint using signer-disjoint validation. Use `--model both` to compare it with the Transformer. Before release, evaluate the selected checkpoint on a separate group of signers whose samples were excluded from training and validation.

The exporter checks the ONNX output against PyTorch before publishing `artifacts/signbridge_winner.onnx`. After independent ZSL evaluation, copy the model into `app/assets/models/` and rebuild for the native target. Browser inference requires a web backend.
