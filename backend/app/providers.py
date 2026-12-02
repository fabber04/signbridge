from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

import httpx

from .config import settings


SUPPORTED_LANGS = {"en", "sn", "nd"}


@dataclass(frozen=True)
class AsrOutput:
    transcript: str
    confidence: float


@dataclass(frozen=True)
class TtsOutput:
    audio_url: str
    provider: str


class AsrProvider(Protocol):
    async def transcribe(self, audio_url: str, language: str) -> AsrOutput: ...


class TtsProvider(Protocol):
    async def synthesize(self, text: str, language: str) -> TtsOutput: ...


class MockAsrProvider:
    async def transcribe(self, audio_url: str, language: str) -> AsrOutput:
        return AsrOutput(
            transcript=f"[mock-{language}] transcript from {audio_url}",
            confidence=0.61,
        )


class SunbirdAsrProvider:
    async def transcribe(self, audio_url: str, language: str) -> AsrOutput:
        if not settings.sunbird_api_url:
            raise RuntimeError("SUNBIRD_API_URL is not configured")
        headers = {}
        if settings.sunbird_api_key:
            headers["Authorization"] = f"Bearer {settings.sunbird_api_key}"
        payload = {"audio_url": audio_url, "language": language}
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(settings.sunbird_api_url, json=payload, headers=headers)
            response.raise_for_status()
            data = response.json()
        return AsrOutput(
            transcript=data.get("text", ""),
            confidence=float(data.get("confidence", 0.0)),
        )


class MockTtsProvider:
    async def synthesize(self, text: str, language: str) -> TtsOutput:
        return TtsOutput(
            audio_url=f"mock://tts/{language}/{text.replace(' ', '_')}",
            provider="mock",
        )


class MansaTtsProvider:
    async def synthesize(self, text: str, language: str) -> TtsOutput:
        if not settings.mansa_api_url:
            raise RuntimeError("MANSA_API_URL is not configured")
        headers = {}
        if settings.mansa_api_key:
            headers["Authorization"] = f"Bearer {settings.mansa_api_key}"
        payload = {"text": text, "language": language}
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(settings.mansa_api_url, json=payload, headers=headers)
            response.raise_for_status()
            data = response.json()
        return TtsOutput(audio_url=data["audio_url"], provider="mansa")


def get_asr_provider() -> AsrProvider:
    if settings.asr_provider == "sunbird":
        return SunbirdAsrProvider()
    return MockAsrProvider()


def get_tts_provider() -> TtsProvider:
    if settings.tts_provider == "mansa":
        return MansaTtsProvider()
    return MockTtsProvider()
