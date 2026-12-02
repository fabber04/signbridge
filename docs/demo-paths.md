# Path A and Path B demo guide

## Path A — Sign → text

1. Accept consent.
2. Open **Path A · Sign→Text**.
3. Prefer live camera if available; otherwise tap a **Simulate Path A gloss** chip.
4. Confirm top-3 + confidence.
5. Tap **Speak via CAIMEX** to polish the gloss into EN/SN/ND and speak it.

Inference order:

1. ONNX model (`assets/models/signbridge_winner.onnx`) when present
2. Else motion **heuristic** on live landmarks
3. Else **simulate** chips for judge walkthroughs

Honest caveat: heuristic/simulate are demo stand-ins until ZSL-trained ONNX ships.

## Path B — Text/speech → sign

1. Open **Path B · Text→Sign**.
2. Tap a quick demo chip (`hello`, `please help me`, …) or type/speak.
3. CAIMEX (or local fuzzy match) maps to a phrase-bank intent.
4. Animated ZSL placeholder plays immediately; reviewed MP4 plays if bundled under `assets/videos/`.

## Data to improve later

- Path A training: AfriSign ZIB (request) or partner-recorded reception glosses
- Path B media: replace placeholders with reviewed ZSL clips for `p001`–`p004`
