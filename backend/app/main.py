from __future__ import annotations

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from .caimex import caimex_client
from .providers import SUPPORTED_LANGS, get_asr_provider, get_tts_provider

app = FastAPI(title="SignBridge Speech + CAIMEX Adapter", version="0.2.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


class AsrRequest(BaseModel):
    audio_url: str = Field(min_length=1)
    language: str = Field(pattern="^(en|sn|nd)$")


class AsrResponse(BaseModel):
    transcript: str
    confidence: float
    needs_confirmation: bool


class TtsRequest(BaseModel):
    text: str = Field(min_length=1, max_length=8000)
    language: str = Field(pattern="^(en|sn|nd)$")


class TtsResponse(BaseModel):
    audio_url: str
    provider: str


class GlossToSentenceRequest(BaseModel):
    gloss_id: str = Field(min_length=1, max_length=120)
    gloss_label: str = Field(min_length=1, max_length=120)
    language: str = Field(pattern="^(en|sn|nd)$")
    display_hint: str = Field(default="", max_length=500)


class GlossToSentenceResponse(BaseModel):
    sentence: str
    language: str
    source: str
    refused: bool
    reason: str


class MatchPhraseRequest(BaseModel):
    text: str = Field(min_length=1, max_length=1000)
    language: str = Field(pattern="^(en|sn|nd)$")


class MatchPhraseResponse(BaseModel):
    phrase_id: str | None
    intent: str | None
    matched_text: str | None
    confidence: float
    needs_confirmation: bool
    source: str
    refused: bool
    reason: str


@app.get("/health")
async def health() -> dict[str, object]:
    caimex = caimex_client.status()
    return {
        "status": "ok",
        "caimex_configured": caimex["configured"],
        "demo_mode": caimex["demo_mode"],
    }


@app.get("/caimex/status")
async def caimex_status() -> dict[str, object]:
    return caimex_client.status()


@app.post("/caimex/gloss-to-sentence", response_model=GlossToSentenceResponse)
async def gloss_to_sentence(req: GlossToSentenceRequest) -> GlossToSentenceResponse:
    if req.language not in SUPPORTED_LANGS:
        raise HTTPException(status_code=400, detail="Unsupported language")
    try:
        out = await caimex_client.gloss_to_sentence(
            gloss_id=req.gloss_id,
            gloss_label=req.gloss_label,
            language=req.language,
            display_hint=req.display_hint,
        )
    except Exception as exc:  # noqa: BLE001 - surface provider failures cleanly
        raise HTTPException(status_code=502, detail=f"CAIMEX gloss failure: {exc}") from exc
    return GlossToSentenceResponse(
        sentence=out.sentence,
        language=out.language,
        source=out.source,
        refused=out.refused,
        reason=out.reason,
    )


@app.post("/caimex/match-phrase", response_model=MatchPhraseResponse)
async def match_phrase(req: MatchPhraseRequest) -> MatchPhraseResponse:
    if req.language not in SUPPORTED_LANGS:
        raise HTTPException(status_code=400, detail="Unsupported language")
    try:
        out = await caimex_client.match_phrase(text=req.text, language=req.language)
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=502, detail=f"CAIMEX match failure: {exc}") from exc
    return MatchPhraseResponse(
        phrase_id=out.phrase_id,
        intent=out.intent,
        matched_text=out.matched_text,
        confidence=out.confidence,
        needs_confirmation=out.needs_confirmation,
        source=out.source,
        refused=out.refused,
        reason=out.reason,
    )


@app.post("/asr", response_model=AsrResponse)
async def transcribe(req: AsrRequest) -> AsrResponse:
    if req.language not in SUPPORTED_LANGS:
        raise HTTPException(status_code=400, detail="Unsupported language")
    provider = get_asr_provider()
    out = await provider.transcribe(req.audio_url, req.language)
    # Keep transcript confirmation required for low-confidence outputs.
    return AsrResponse(
        transcript=out.transcript,
        confidence=out.confidence,
        needs_confirmation=out.confidence < 0.75,
    )


@app.post("/tts", response_model=TtsResponse)
async def synthesize(req: TtsRequest) -> TtsResponse:
    if req.language not in SUPPORTED_LANGS:
        raise HTTPException(status_code=400, detail="Unsupported language")
    provider = get_tts_provider()
    out = await provider.synthesize(req.text, req.language)
    return TtsResponse(audio_url=out.audio_url, provider=out.provider)
