"""Generate short placeholder phrase videos for Path B demos.

These are NOT reviewed ZSL recordings. They exist so the Flutter video player
path works until community-validated clips replace them.
"""

from __future__ import annotations

from pathlib import Path

import imageio.v2 as imageio
import numpy as np
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "app" / "assets" / "videos"

PHRASES = (
    ("p001_hello.mp4", "HELLO", "GREETING", (32, 96, 160)),
    ("p002_help.mp4", "HELP ME", "REQUEST_HELP", (160, 64, 48)),
    ("p003_interpreter.mp4", "INTERPRETER", "NEED_INTERPRETER", (48, 112, 72)),
    ("p004_wait.mp4", "PLEASE WAIT", "WAIT_RESPONSE", (96, 72, 140)),
)


def _font(size: int):
    for name in (
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/arial.ttf",
        "DejaVuSans-Bold.ttf",
    ):
        try:
            return ImageFont.truetype(name, size=size)
        except OSError:
            continue
    return ImageFont.load_default()


def _frame(label: str, intent: str, color: tuple[int, int, int], t: float) -> np.ndarray:
    img = Image.new("RGB", (640, 360), (18, 22, 28))
    draw = ImageDraw.Draw(img)

    # Soft gradient band
    for y in range(360):
        shade = int(18 + 22 * (y / 360))
        draw.line([(0, y), (640, y)], fill=(shade, shade + 4, shade + 10))

    cx, cy = 320, 170
    lift = abs(np.sin(np.pi * t))
    wave = np.sin(6 * np.pi * t)

    # Torso / head
    draw.ellipse((cx - 78, cy - 78, cx + 78, cy + 78), fill=color)
    draw.rounded_rectangle((cx - 34, cy - 4, cx + 34, cy + 70), radius=18, fill=(240, 240, 240))
    draw.ellipse((cx - 26, cy - 58, cx + 26, cy - 8), fill=(250, 230, 210))

    if intent == "GREETING":
        left = (cx - 70, cy + 70)
        right = (cx + 55 + int(18 * wave * lift), cy + 70 - int(95 * lift))
    elif intent == "REQUEST_HELP":
        left = (cx - 70 + int(26 * lift), cy + 70 - int(40 * lift))
        right = (cx + 55 - int(20 * lift), cy + 70 - int(55 * lift))
    elif intent == "NEED_INTERPRETER":
        left = (cx - 70 + int(18 * lift), cy + 70 - int((48 + 12 * wave) * lift))
        right = (cx + 55 - int(18 * lift), cy + 70 - int((48 - 12 * wave) * lift))
    else:
        left = (cx - 70 - int(16 * lift), cy + 70 - int(55 * lift))
        right = (cx + 55 + int(16 * lift), cy + 70 - int(55 * lift))

    draw.line([(cx - 28, cy + 10), (cx - 48, cy + 40), left], fill=(240, 240, 240), width=14)
    draw.line([(cx + 28, cy + 10), (cx + 48, cy + 40), right], fill=(240, 240, 240), width=14)
    draw.ellipse((left[0] - 10, left[1] - 10, left[0] + 10, left[1] + 10), fill=(250, 230, 210))
    draw.ellipse((right[0] - 10, right[1] - 10, right[0] + 10, right[1] + 10), fill=(250, 230, 210))

    title = _font(36)
    small = _font(18)
    draw.text((24, 18), "SignBridge · Path B placeholder", fill=(220, 230, 240), font=small)
    draw.text((24, 300), label, fill=(255, 255, 255), font=title)
    draw.text((24, 336), "Replace with reviewed ZSL clip before production", fill=(190, 200, 210), font=small)
    return np.asarray(img)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    fps = 12
    seconds = 2.5
    frames = int(fps * seconds)
    for filename, label, intent, color in PHRASES:
        path = OUT_DIR / filename
        writer = imageio.get_writer(path, fps=fps, codec="libx264", quality=8)
        try:
            for i in range(frames):
                t = i / max(frames - 1, 1)
                writer.append_data(_frame(label, intent, color, t))
        finally:
            writer.close()
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
