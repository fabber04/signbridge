from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable

import numpy as np


SEQUENCE_LENGTH = 30
FEATURE_DIM = 2 * (2 * 21 * 3 + 33 * 3 + 52)
GLOSS_IDS = (
    "zsl_greeting_hello",
    "zsl_help_request",
    "zsl_need_interpreter",
    "zsl_wait_moment",
)


@dataclass(frozen=True)
class LandmarkFrame:
    """Structured frame used by both training and app-side preprocessing."""

    left_hand: np.ndarray  # [21, 3] or empty when not detected
    right_hand: np.ndarray  # [21, 3] or empty when not detected
    pose: np.ndarray  # [33, 3] MediaPipe pose landmarks in index order
    face_blendshapes: np.ndarray  # [52]


def _safe_scale(shoulder_span: float) -> float:
    return min(10.0, max(1e-6, shoulder_span))


def normalize_frame(
    frame: LandmarkFrame,
    left_shoulder_xyz: np.ndarray,
    right_shoulder_xyz: np.ndarray,
) -> np.ndarray:
    """Center around shoulders and scale by shoulder width."""
    center = (left_shoulder_xyz + right_shoulder_xyz) / 2.0
    shoulder_span = float(np.linalg.norm(left_shoulder_xyz - right_shoulder_xyz))
    scale = _safe_scale(shoulder_span)

    def normalize_points(points: np.ndarray) -> np.ndarray:
        return (points - center) / scale

    def normalize_hand(points: np.ndarray) -> np.ndarray:
        return normalize_points(points).reshape(-1) if points.size else np.zeros(21 * 3, dtype=np.float32)

    left_flat = normalize_hand(frame.left_hand)
    right_flat = normalize_hand(frame.right_hand)
    pose_flat = normalize_points(frame.pose).reshape(-1)
    blend = frame.face_blendshapes.astype(np.float32)
    return np.concatenate([left_flat, right_flat, pose_flat, blend], dtype=np.float32)


def stack_sequence(
    frames: Iterable[np.ndarray],
    sequence_length: int = SEQUENCE_LENGTH,
    include_velocity: bool = True,
) -> np.ndarray:
    """Pad/trim to fixed length and append velocity features."""
    frame_list = list(frames)
    if not frame_list:
        raise ValueError("Expected at least one frame in sequence")

    feat_dim = frame_list[0].shape[0]
    arr = np.zeros((sequence_length, feat_dim), dtype=np.float32)
    used = min(sequence_length, len(frame_list))
    arr[:used, :] = np.asarray(frame_list[:used], dtype=np.float32)
    if used < sequence_length:
        arr[used:, :] = arr[used - 1, :]

    if not include_velocity:
        return arr

    velocity = np.zeros_like(arr)
    velocity[1:, :] = arr[1:, :] - arr[:-1, :]
    return np.concatenate([arr, velocity], axis=1, dtype=np.float32)

