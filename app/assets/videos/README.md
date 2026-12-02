# Path B phrase clips

Expected filenames (referenced by `assets/data/phrases.yaml`):

- `p001_hello.mp4`
- `p002_help.mp4`
- `p003_interpreter.mp4`
- `p004_wait.mp4`

These must be community-validated recordings by consenting fluent ZSL signers.

Until clips are bundled, the Flutter UI shows an **animated sign preview** for Path B so the text→intent→sign flow remains demoable.

Optional generator (needs ffmpeg available on PATH):

```bash
python scripts/generate_demo_phrase_videos.py
```
