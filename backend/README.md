# SignBridge Backend (Optional Speech Adapter)

This service is optional for MVP and mainly targets Shona/Ndebele ASR/TTS integration.

English speech should run on-device in the mobile app where possible.

## Run

```bash
cd backend
python -m venv .venv
. .venv/Scripts/activate  # PowerShell: .venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8000
```

## Endpoints

- `GET /health`
- `POST /asr` body: `{ "audio_url": "...", "language": "sn|nd|en" }`
- `POST /tts` body: `{ "text": "...", "language": "sn|nd|en" }`

`/asr` returns `needs_confirmation=true` when confidence is low, so the app can ask the user to confirm transcript before phrase mapping.

## Provider Selection

Environment variables:

- `ASR_PROVIDER=mock|sunbird`
- `TTS_PROVIDER=mock|mansa`
- `SUNBIRD_API_URL=...`
- `SUNBIRD_API_KEY=...`
- `MANSA_API_URL=...`
- `MANSA_API_KEY=...`
