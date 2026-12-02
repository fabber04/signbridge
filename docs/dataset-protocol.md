# SignBridge ZSL Dataset Protocol (MVP)

## 1) Purpose

This protocol defines how SignBridge collects and uses Zimbabwean Sign Language (ZSL) data for the first MVP, focused on a narrow phrase assistant.

The MVP is an accessibility support tool and does not replace qualified interpreters in medical, legal, emergency, or other high-stakes situations.

## 2) Scope

- One domain per milestone (start with reception desk interactions).
- 50-100 isolated signs and short expressions for initial recognition.
- Reverse translation uses reviewed recorded ZSL clips, not avatar generation.

## 3) Governance and Participation

- Deaf Zimbabweans and Deaf-led organizations are co-designers, not only testers.
- Contributors are compensated for recording and annotation work.
- Gloss definitions and phrase mappings are signed off by language experts before release.

## 4) Consent Requirements

Each signer must provide explicit, documented consent for:

- recording and storage,
- annotation,
- model training and evaluation,
- internal sharing among project collaborators,
- any external sharing or commercial use.

Consent must include a withdrawal process and data retention timeline.

## 5) Recording Standard

- Capture front-facing torso, both hands, and face.
- Record in varied environments: lighting, background, and camera distance.
- Include diverse signers (age, gender, signing style, dominant hand).
- Keep metadata: signer ID (pseudonymous), session ID, device, fps, and locale.

## 6) Annotation Standard

- Use a canonical gloss label per sample and optional variant tags.
- Store translations for English (`en`), Shona (`sn`), and Ndebele (`nd`).
- Mark orientation-sensitive signs (`flip_safe: false`) before augmentation.
- Track reviewer identity and review status for each sample.

## 7) Splits and Evaluation

- Split train/validation/test by signer (no signer overlap between splits).
- Report Top-1, Top-3, confusion matrix, and per-signer performance.
- Publish uncertainty thresholds used in app behavior.

## 8) Privacy and Security

- Prefer landmark-only exports for model training where possible.
- Encrypt media at rest and in transit.
- Restrict access by role and log access events.
- Define retention and secure deletion policy for raw recordings.

## 9) Release Safety Rules

Before deployment:

- Validate phrase bank entries with ZSL reviewers.
- Validate ASR/TTS quality separately for English, Shona, and Ndebele.
- Ensure uncertainty UI is enabled and fallback text entry is always available.
- Display "no reliable match" state when confidence is low.
