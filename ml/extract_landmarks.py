from __future__ import annotations

import argparse
from collections.abc import Iterator
from pathlib import Path

import cv2
import mediapipe as mp
import numpy as np

from signbridge_ml.features import LandmarkFrame, normalize_frame, stack_sequence


def read_landmarks(
    video: Path, model: Path, start: float, duration: float
) -> Iterator[np.ndarray | None]:
    vision = mp.tasks.vision
    options = vision.HolisticLandmarkerOptions(
        base_options=mp.tasks.BaseOptions(model_asset_path=str(model)),
        running_mode=vision.RunningMode.IMAGE,
        min_face_suppression_threshold=0.5,
        min_pose_suppression_threshold=0.5,
    )
    capture = cv2.VideoCapture(str(video))
    try:
        fps = capture.get(cv2.CAP_PROP_FPS)
        if not capture.isOpened() or not np.isfinite(fps) or fps <= 0:
            raise ValueError(f"Could not decode video or determine its frame rate: {video}")
        first_frame = round(start * fps)
        if first_frame and not capture.set(cv2.CAP_PROP_POS_FRAMES, first_frame):
            raise ValueError(f"Could not seek to {start} seconds in {video}")
        with vision.HolisticLandmarker.create_from_options(options) as detector:
            for _ in range(round(duration * fps)):
                ok, frame = capture.read()
                if not ok:
                    break
                image = mp.Image(
                    image_format=mp.ImageFormat.SRGB,
                    data=cv2.cvtColor(frame, cv2.COLOR_BGR2RGB),
                )
                result = detector.detect(image)
                counts = (
                    len(result.left_hand_landmarks),
                    len(result.right_hand_landmarks),
                    len(result.pose_landmarks),
                )
                if counts not in {(21, 21, 33), (0, 21, 33), (21, 0, 33)}:
                    yield None
                    continue
                pose = points(result.pose_landmarks)
                landmarks = LandmarkFrame(
                    left_hand=points(result.left_hand_landmarks),
                    right_hand=points(result.right_hand_landmarks),
                    pose=pose,
                    # The app uses the default Holistic options and supplies zeros.
                    face_blendshapes=np.zeros(52, dtype=np.float32),
                )
                yield normalize_frame(landmarks, pose[11], pose[12])
    finally:
        capture.release()


def points(landmarks) -> np.ndarray:
    return np.array([(point.x, point.y, point.z) for point in landmarks], dtype=np.float32)


def extract_sequence(video: Path, model: Path, start: float, duration: float) -> np.ndarray:
    if not np.isfinite([start, duration]).all() or start < 0 or duration <= 0:
        raise ValueError("Start must be nonnegative and duration must be positive and finite")
    frames = [
        frame
        for frame in read_landmarks(video, model, start, duration)
        if frame is not None and np.isfinite(frame).all()
    ]
    if len(frames) < 12:
        raise ValueError(f"Only {len(frames)} frames had usable pose and at least one hand. SignBridge needs at least 12.")
    return stack_sequence(frames)


def main() -> None:
    parser = argparse.ArgumentParser(description="Extract features from one isolated sign")
    parser.add_argument("--video", type=Path, required=True)
    parser.add_argument("--model", type=Path, required=True, help="MediaPipe Holistic .task bundle")
    parser.add_argument("--start", type=float, default=0, help="Start offset in seconds")
    parser.add_argument("--duration", type=float, required=True, help="Annotated sign duration in seconds")
    parser.add_argument("--out", type=Path, required=True, help="Output .npy feature file")
    args = parser.parse_args()
    if args.out.suffix != ".npy":
        parser.error("--out must end in .npy")

    features = extract_sequence(args.video, args.model, args.start, args.duration)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    np.save(args.out, features)
    print(f"Saved {features.shape} features to {args.out}")


if __name__ == "__main__":
    main()
