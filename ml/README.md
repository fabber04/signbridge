# SignBridge ZSL recognition

The reception model takes a float32 tensor shaped `[1, 30, 554]` and returns four logits in the label order below. Each training sample is one isolated sign with documented consent for training and evaluation. Follow the [dataset protocol](../docs/dataset-protocol.md).

| Label | Gloss ID |
| --- | --- |
| `0` | `zsl_greeting_hello` |
| `1` | `zsl_help_request` |
| `2` | `zsl_need_interpreter` |
| `3` | `zsl_wait_moment` |

## Prepare samples

Use the same Google MediaPipe Holistic output as the app. Each frame reserves 21 points per hand, 33 pose points and 52 face blendshape scores, in MediaPipe order. Keep frames with full pose and at least one hand. A missing hand is encoded as zeros after normalization. Absent blendshape scores are zeros. Pass pose points 11 and 12 to `normalize_frame` as the shoulders. Use `stack_sequence` to repeat the last frame when padding and append first differences. Save each `[30, 554]` array as a float32 `.npy` file. Regenerate older features if they used a different missing-hand convention.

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

Training defaults to the BiLSTM and selects the checkpoint using signer-disjoint validation. Use `--model both` to compare it with the Transformer. Collect the four glosses from at least three signers to exercise the training, validation and independent evaluation stages. Use more signers for a meaningful accuracy estimate. Keep signer IDs consistent across manifests and reserve the independent evaluation recordings before training.

Prepare those recordings as a separate dataset, then evaluate the exported ONNX file directly.

```powershell
python evaluate_onnx.py --model artifacts/signbridge_winner.onnx --training-report artifacts/training_report.json --manifest held-out/manifest.json
```

The evaluator rejects overlap with training or validation signers. It reports top-1 and top-3 accuracy, a confusion matrix (rows are actual glosses and columns are predictions), results by signer, and the share of samples above the app's confidence threshold.

The exporter checks the ONNX output against PyTorch before publishing `artifacts/signbridge_winner.onnx`. After independent ZSL evaluation, copy the model into `app/assets/models/` and rebuild for the native target. Browser inference requires a web backend.

## Unlabeled motion pretraining

For footage cleared for the intended use, `pretrain_motion.py` learns to predict short-term landmark movement and compares its error with a no-motion baseline on disjoint time sections. The checkpoint contains the BiLSTM encoder. Test it as an optional starting point with `train.py --motion-encoder artifacts/motion_encoder.pt` alongside the normal training arguments. Compare it with a fresh initialization on the same labeled evaluation split before selecting a model. Use different signers for final evaluation and exclude them from any pretraining footage.
