# CAIMEX + E-Novate wiring

SignBridge uses CAIMEX as the required OpenAI-compatible language layer.

## What CAIMEX does here

1. **Gloss → sentence** (`POST /caimex/gloss-to-sentence`)  
   Turns a recognized ZSL gloss into a natural English / Shona / Ndebele sentence with safety rules.

2. **Text → supported phrase** (`POST /caimex/match-phrase`)  
   Semantically maps hearing-user text onto the reviewed phrase bank (never invents phrase IDs).

3. **Safety prompts**  
   Refuse medical/legal/financial invention, refuse abusive/out-of-scope content, require catalog-only phrase IDs.

## Setup

1. Create a key at [CAIMEX API keys](https://caimex.ai) (`sk-or-...`).
2. Copy `backend/.env.example` → `backend/.env` and set:

```bash
CAIMEX_API_KEY=sk-or-...
CAIMEX_API_BASE_URL=https://api.caimex.ai/v1
CAIMEX_MODEL=caimex/auto
DEMO_MODE=false
```

3. Restart the backend. `GET /caimex/status` should show `"configured": true` and `"demo_mode": false`.

## Demo mode

If `CAIMEX_API_KEY` is empty (or `DEMO_MODE=true`), the backend uses local catalog fallbacks so judges can still walk the reception-desk flow offline.

## Demo script (2–3 minutes)

1. Accept the in-app safety banner.
2. Sign HELLO / HELP → show top-3 + confidence → **Speak via CAIMEX**.
3. Type or speak “I need an interpreter” → CAIMEX matches `NEED_INTERPRETER` → play reviewed ZSL clip.
4. Show uncertain path: unclear sign → top-3 + typed fallback.
5. Mention camera landmarks stay on-device; only gloss/text go to CAIMEX.
