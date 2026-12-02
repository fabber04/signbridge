from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import httpx
import yaml

from .config import settings


_LANG_NAMES = {
    "en": "English",
    "sn": "Shona (chiShona)",
    "nd": "Ndebele (isiNdebele)",
}

_SAFETY_SYSTEM = """You are SignBridge's language layer for Zimbabwean Sign Language (ZSL) accessibility.

Safety rules (always follow):
- Never invent medical, legal, or financial advice.
- Never invent signs, glosses, intents, or phrase IDs that are not in the provided catalog.
- Prefer short, clear, respectful phrasing suitable for a reception desk.
- If input is unsafe, abusive, or out of scope, refuse and ask the user to rephrase.
- If uncertain, say so and suggest a supported fallback phrase.
- Output must be valid JSON only, with no markdown fences.
"""


@dataclass(frozen=True)
class GlossSentenceResult:
    sentence: str
    language: str
    source: str
    refused: bool
    reason: str


@dataclass(frozen=True)
class PhraseMatchResult:
    phrase_id: str | None
    intent: str | None
    matched_text: str | None
    confidence: float
    needs_confirmation: bool
    source: str
    refused: bool
    reason: str


def _repo_data_path(name: str) -> Path:
    # backend/app/caimex.py -> SignBridge/data/<name>
    return Path(__file__).resolve().parents[2] / "data" / name


def load_phrase_catalog() -> list[dict[str, Any]]:
    path = _repo_data_path("phrases.yaml")
    with path.open(encoding="utf-8") as handle:
        doc = yaml.safe_load(handle)
    return list(doc.get("phrases") or [])


def load_gloss_catalog() -> list[dict[str, Any]]:
    path = _repo_data_path("glosses.yaml")
    with path.open(encoding="utf-8") as handle:
        doc = yaml.safe_load(handle)
    return list(doc.get("glosses") or [])


def _extract_json(text: str) -> dict[str, Any]:
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned)
        cleaned = re.sub(r"\s*```$", "", cleaned)
    try:
        data = json.loads(cleaned)
        if isinstance(data, dict):
            return data
    except json.JSONDecodeError:
        pass
    match = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
    if not match:
        raise ValueError("CAIMEX response was not valid JSON")
    data = json.loads(match.group(0))
    if not isinstance(data, dict):
        raise ValueError("CAIMEX JSON payload must be an object")
    return data


class CaimexClient:
    def __init__(self) -> None:
        self._phrases = load_phrase_catalog()
        self._glosses = load_gloss_catalog()

    @property
    def configured(self) -> bool:
        return bool(settings.caimex_api_key.strip())

    @property
    def demo_mode(self) -> bool:
        return settings.demo_mode or not self.configured

    def status(self) -> dict[str, Any]:
        return {
            "configured": self.configured,
            "demo_mode": self.demo_mode,
            "base_url": settings.caimex_api_base_url,
            "model": settings.caimex_model,
            "phrase_count": len(self._phrases),
            "gloss_count": len(self._glosses),
        }

    async def gloss_to_sentence(
        self,
        *,
        gloss_id: str,
        gloss_label: str,
        language: str,
        display_hint: str = "",
    ) -> GlossSentenceResult:
        if language not in _LANG_NAMES:
            raise ValueError("Unsupported language")

        if self.demo_mode:
            return self._demo_gloss_to_sentence(
                gloss_id=gloss_id,
                gloss_label=gloss_label,
                language=language,
                display_hint=display_hint,
            )

        catalog = [
            {
                "id": g.get("id"),
                "canonical_gloss": g.get("canonical_gloss"),
                "translations": g.get("translations", {}),
            }
            for g in self._glosses
        ]
        user_prompt = {
            "task": "gloss_to_sentence",
            "language": language,
            "language_name": _LANG_NAMES[language],
            "gloss_id": gloss_id,
            "gloss_label": gloss_label,
            "display_hint": display_hint,
            "catalog": catalog,
            "output_schema": {
                "sentence": "natural sentence in the target language",
                "refused": False,
                "reason": "short reason if refused, else empty string",
            },
        }
        content = await self._chat(
            [
                {"role": "system", "content": _SAFETY_SYSTEM},
                {
                    "role": "user",
                    "content": (
                        "Convert the recognized ZSL gloss into one natural sentence "
                        "in the requested language. Use catalog translations when available. "
                        "Do not invent unsupported meanings.\n\n"
                        f"{json.dumps(user_prompt, ensure_ascii=False)}"
                    ),
                },
            ]
        )
        data = _extract_json(content)
        sentence = str(data.get("sentence") or "").strip()
        refused = bool(data.get("refused", False))
        reason = str(data.get("reason") or "").strip()
        if refused or not sentence:
            return GlossSentenceResult(
                sentence=display_hint or gloss_label,
                language=language,
                source="caimex_refused",
                refused=True,
                reason=reason or "CAIMEX refused or returned an empty sentence",
            )
        return GlossSentenceResult(
            sentence=sentence,
            language=language,
            source="caimex",
            refused=False,
            reason="",
        )

    async def match_phrase(
        self,
        *,
        text: str,
        language: str,
    ) -> PhraseMatchResult:
        if language not in _LANG_NAMES:
            raise ValueError("Unsupported language")
        cleaned = text.strip()
        if not cleaned:
            return PhraseMatchResult(
                phrase_id=None,
                intent=None,
                matched_text=None,
                confidence=0.0,
                needs_confirmation=True,
                source="empty",
                refused=False,
                reason="Empty input",
            )

        if self.demo_mode:
            return self._demo_match_phrase(text=cleaned, language=language)

        catalog = [
            {
                "id": p.get("id"),
                "intent": p.get("intent"),
                "text": (p.get("text") or {}).get(language, []),
            }
            for p in self._phrases
        ]
        user_prompt = {
            "task": "match_phrase",
            "language": language,
            "language_name": _LANG_NAMES[language],
            "user_text": cleaned,
            "catalog": catalog,
            "output_schema": {
                "phrase_id": "id from catalog or null",
                "intent": "intent from catalog or null",
                "matched_text": "best catalog phrase text or null",
                "confidence": 0.0,
                "needs_confirmation": True,
                "refused": False,
                "reason": "short reason",
            },
        }
        content = await self._chat(
            [
                {"role": "system", "content": _SAFETY_SYSTEM},
                {
                    "role": "user",
                    "content": (
                        "Match the hearing user's message to exactly one supported phrase "
                        "from the catalog, or null if none fit. Prefer semantic intent over "
                        "exact wording. Confidence must be between 0 and 1.\n\n"
                        f"{json.dumps(user_prompt, ensure_ascii=False)}"
                    ),
                },
            ]
        )
        data = _extract_json(content)
        phrase_id = data.get("phrase_id")
        intent = data.get("intent")
        matched_text = data.get("matched_text")
        confidence = float(data.get("confidence") or 0.0)
        confidence = max(0.0, min(1.0, confidence))
        refused = bool(data.get("refused", False))
        reason = str(data.get("reason") or "").strip()
        needs_confirmation = bool(data.get("needs_confirmation", confidence < 0.75))

        if phrase_id is not None:
            phrase_id = str(phrase_id)
            known_ids = {str(p.get("id")) for p in self._phrases}
            if phrase_id not in known_ids:
                return PhraseMatchResult(
                    phrase_id=None,
                    intent=None,
                    matched_text=None,
                    confidence=0.0,
                    needs_confirmation=True,
                    source="caimex_invalid_id",
                    refused=True,
                    reason="CAIMEX returned an unknown phrase id",
                )

        return PhraseMatchResult(
            phrase_id=None if phrase_id in (None, "null", "") else phrase_id,
            intent=None if intent in (None, "null", "") else str(intent),
            matched_text=None
            if matched_text in (None, "null", "")
            else str(matched_text),
            confidence=confidence,
            needs_confirmation=needs_confirmation or refused,
            source="caimex",
            refused=refused,
            reason=reason,
        )

    async def _chat(self, messages: list[dict[str, str]]) -> str:
        headers = {
            "Authorization": f"Bearer {settings.caimex_api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": settings.caimex_model,
            "temperature": 0.2,
            "messages": messages,
        }
        async with httpx.AsyncClient(timeout=45.0) as client:
            response = await client.post(
                f"{settings.caimex_api_base_url.rstrip('/')}/chat/completions",
                headers=headers,
                json=payload,
            )
            response.raise_for_status()
            data = response.json()
        try:
            return str(data["choices"][0]["message"]["content"])
        except (KeyError, IndexError, TypeError) as exc:
            raise RuntimeError("Unexpected CAIMEX chat response shape") from exc

    def _demo_gloss_to_sentence(
        self,
        *,
        gloss_id: str,
        gloss_label: str,
        language: str,
        display_hint: str,
    ) -> GlossSentenceResult:
        for gloss in self._glosses:
            if str(gloss.get("id")) == gloss_id or str(gloss.get("canonical_gloss")) == gloss_label:
                translations = gloss.get("translations") or {}
                sentence = str(translations.get(language) or display_hint or gloss_label)
                return GlossSentenceResult(
                    sentence=sentence,
                    language=language,
                    source="demo_catalog",
                    refused=False,
                    reason="",
                )
        return GlossSentenceResult(
            sentence=display_hint or gloss_label,
            language=language,
            source="demo_fallback",
            refused=False,
            reason="",
        )

    def _demo_match_phrase(self, *, text: str, language: str) -> PhraseMatchResult:
        needle = re.sub(r"\s+", " ", text.strip().lower())
        best: tuple[float, dict[str, Any], str] | None = None
        for phrase in self._phrases:
            options = (phrase.get("text") or {}).get(language, []) or []
            for option in options:
                option_norm = str(option).strip().lower()
                if needle == option_norm:
                    score = 1.0
                elif needle in option_norm or option_norm in needle:
                    score = 0.86
                else:
                    # lightweight token overlap for demo without CAIMEX
                    a = set(needle.split())
                    b = set(option_norm.split())
                    if not a or not b:
                        continue
                    score = len(a & b) / max(len(a | b), 1)
                    if score < 0.45:
                        continue
                if best is None or score > best[0]:
                    best = (score, phrase, str(option))
        if best is None:
            return PhraseMatchResult(
                phrase_id=None,
                intent=None,
                matched_text=None,
                confidence=0.0,
                needs_confirmation=True,
                source="demo_no_match",
                refused=False,
                reason="No supported phrase matched in demo mode",
            )
        score, phrase, matched = best
        return PhraseMatchResult(
            phrase_id=str(phrase.get("id")),
            intent=str(phrase.get("intent")),
            matched_text=matched,
            confidence=score,
            needs_confirmation=score < 0.75,
            source="demo",
            refused=False,
            reason="",
        )


caimex_client = CaimexClient()
