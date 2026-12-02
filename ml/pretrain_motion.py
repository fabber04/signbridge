from __future__ import annotations

import argparse
import json
from collections import deque
from pathlib import Path

import numpy as np
import torch
from torch import nn
from torch.utils.data import DataLoader, TensorDataset

from extract_landmarks import read_landmarks
from signbridge_ml.features import FEATURE_DIM, GLOSS_IDS, SEQUENCE_LENGTH, stack_sequence
from signbridge_ml.models import build_model


def make_examples(video: Path, landmarker: Path, offsets: list[float], duration: float) -> TensorDataset:
    inputs, targets = [], []
    horizon = 3
    history = deque(maxlen=SEQUENCE_LENGTH + horizon)
    for offset in offsets:
        history.clear()
        count = len(inputs)
        for frame in read_landmarks(video, landmarker, offset, duration):
            if frame is None or not np.isfinite(frame).all():
                history.clear()
                continue
            history.append(frame)
            if len(history) == history.maxlen:
                frames = list(history)
                inputs.append(stack_sequence(frames[:SEQUENCE_LENGTH]))
                targets.append(frames[-1] - frames[SEQUENCE_LENGTH - 1])
        print(f"{offset:g}s: {len(inputs) - count} contiguous motion windows", flush=True)
    if not inputs:
        raise ValueError("No contiguous windows with usable pose and at least one hand")
    return TensorDataset(torch.from_numpy(np.stack(inputs)), torch.from_numpy(np.stack(targets)))


def main() -> None:
    parser = argparse.ArgumentParser(description="Pretrain a BiLSTM encoder on unlabeled landmark motion")
    parser.add_argument("--video", type=Path, required=True)
    parser.add_argument("--landmarker", type=Path, required=True)
    parser.add_argument("--train-starts", type=float, nargs="+", required=True)
    parser.add_argument("--held-out-starts", type=float, nargs="+", required=True)
    parser.add_argument("--duration", type=float, default=4)
    parser.add_argument("--epochs", type=int, default=6)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    offsets = sorted(args.train_starts + args.held_out_starts)
    if (
        not np.isfinite([*offsets, args.duration]).all()
        or offsets[0] < 0
        or args.duration <= 0
        or args.epochs < 1
        or any(b - a < args.duration for a, b in zip(offsets, offsets[1:]))
    ):
        parser.error("Use finite, nonnegative starts, positive duration and epochs, and disjoint sections")

    torch.manual_seed(42)
    training = make_examples(args.video, args.landmarker, args.train_starts, args.duration)
    held_out = make_examples(args.video, args.landmarker, args.held_out_starts, args.duration)
    model = build_model("bilstm", FEATURE_DIM, len(GLOSS_IDS))
    # Average only the observed frames, using the same encoder as the phrase classifier.
    decoder = nn.Linear(model.lstm.hidden_size * 2, FEATURE_DIM // 2)
    optimizer = torch.optim.AdamW([*model.lstm.parameters(), *decoder.parameters()], lr=3e-4)
    loss = nn.MSELoss()
    for _ in range(args.epochs):
        for features, movement in DataLoader(training, batch_size=32, shuffle=True):
            optimizer.zero_grad()
            encoded, _ = model.lstm(features)
            loss(decoder(encoded.mean(dim=1)), movement).backward()
            optimizer.step()

    model.eval()
    with torch.inference_mode():
        features, movement = held_out.tensors
        encoded, _ = model.lstm(features)
        forecast_error = loss(decoder(encoded.mean(dim=1)), movement).item()
        baseline_error = movement.square().mean().item()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    torch.save(model.lstm.state_dict(), args.out)
    print(json.dumps({
        "training_windows": len(training),
        "held_out_windows": len(held_out),
        "forecast_mse": forecast_error,
        "no_motion_baseline_mse": baseline_error,
        "encoder": str(args.out),
    }, indent=2))


if __name__ == "__main__":
    main()
