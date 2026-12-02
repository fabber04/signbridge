# SignBridge Flutter App (MVP Shell)

## What is implemented

- Camera capture (front camera) and on-device MediaPipe Holistic landmark extraction.
- Shoulder-normalized sequence buffering with velocity channels.
- Top-3 candidate UX with uncertainty flag.
- Typed/speech message mapping to reviewed ZSL phrase clips.
- On-device English TTS path and optional backend speech adapter path for Shona/Ndebele.

## Run

```bash
cd app
flutter pub get
flutter run
```

## Notes

- Add actual phrase video files under `assets/videos/`.
- MediaPipe model bundling may require:

```bash
dart run mediapipe_core:bundle_models
```

- For Shona/Ndebele speech route, run backend service at `http://10.0.2.2:8000` for Android emulator.
