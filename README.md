# SignBridge

Two-way Zimbabwean Sign Language (ZSL) translator MVP for reception-desk communication (English, Shona, Ndebele), built for Econet E-Novate Hackathon 2026 with a required **CAIMEX** language layer.

## Repository layout

- `app/` Flutter mobile app for two-way phrase interactions + live camera recognition.
- `ml/` training and ONNX export pipeline (BiLSTM vs small Transformer).
- `backend/` FastAPI adapter: ASR/TTS + **CAIMEX** gloss→sentence and text→phrase.
- `data/` phrase and gloss schema templates.
- `docs/` dataset protocol and [CAIMEX hackathon wiring](docs/caimex-hackathon.md).

## MVP constraints

- Narrow domain, 50-100 signs first.
- Sign-to-text uses locally trained ZSL models (not imported ASL labels).
- Text/speech-to-sign uses reviewed recorded ZSL clips.
- Must show uncertainty and offer correction fallback.
- CAIMEX never invents unsupported phrase IDs; demo mode falls back to the local catalog.

## Quick start

```bash
# Backend
cd backend
python -m venv .venv
.\.venv\Scripts\pip install -r requirements.txt
copy .env.example .env   # set CAIMEX_API_KEY for live CAIMEX
.\.venv\Scripts\python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8000

# Flutter app
cd ../app
flutter pub get
flutter run -d chrome   # or an Android emulator / device
```

See `docs/caimex-hackathon.md` for judge demo script and CAIMEX env vars.

## Two-way paths

- **Path A (Sign→Text):** live/heuristic/simulate recognition → CAIMEX sentence → speech. See `docs/demo-paths.md`.
- **Path B (Text→Sign):** speech/text → CAIMEX phrase match → animated ZSL preview (or reviewed MP4 in `app/assets/videos/`).
