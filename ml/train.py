from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import torch
from torch import nn
from tqdm import tqdm

from signbridge_ml.data import make_loaders, read_manifest, signer_split
from signbridge_ml.features import FEATURE_DIM, GLOSS_IDS, SEQUENCE_LENGTH
from signbridge_ml.models import build_model


def train_epoch(model: nn.Module, loader, optimizer, criterion, device: torch.device) -> float:
    model.train()
    running_loss = 0.0
    for features, labels in tqdm(loader, desc="train", leave=False):
        features = features.to(device)
        labels = labels.to(device)
        optimizer.zero_grad()
        logits = model(features)
        loss = criterion(logits, labels)
        loss.backward()
        optimizer.step()
        running_loss += loss.item() * features.size(0)
    return running_loss / len(loader.dataset)


def evaluate(model: nn.Module, loader, device: torch.device) -> dict[str, float]:
    model.eval()
    correct_top1 = 0
    correct_top3 = 0
    total = 0
    with torch.no_grad():
        for features, labels in loader:
            features = features.to(device)
            labels = labels.to(device)
            logits = model(features)
            top1 = logits.argmax(dim=1)
            top3 = logits.topk(k=min(3, logits.shape[1]), dim=1).indices
            correct_top1 += (top1 == labels).sum().item()
            correct_top3 += (top3 == labels.unsqueeze(1)).any(dim=1).sum().item()
            total += labels.size(0)
    return {
        "top1": correct_top1 / max(total, 1),
        "top3": correct_top3 / max(total, 1),
    }


def run_training(
    model: nn.Module,
    train_loader,
    validation_loader,
    device: torch.device,
    epochs: int,
    lr: float,
) -> tuple[dict[str, float], dict]:
    criterion = nn.CrossEntropyLoss()
    optimizer = torch.optim.AdamW(model.parameters(), lr=lr, weight_decay=1e-2)
    best = {"top1": 0.0, "top3": 0.0}
    best_state = None
    for _ in range(epochs):
        train_epoch(model, train_loader, optimizer, criterion, device)
        metrics = evaluate(model, validation_loader, device)
        if metrics["top1"] >= best["top1"]:
            best = metrics
            best_state = {k: v.detach().cpu().clone() for k, v in model.state_dict().items()}
    if best_state is None:
        raise RuntimeError("No model state captured during training")
    return best, best_state


def main() -> None:
    parser = argparse.ArgumentParser(description="Train SignBridge isolated-sign models")
    parser.add_argument("--manifest", type=Path, required=True, help="Path to feature manifest JSON")
    parser.add_argument("--outdir", type=Path, default=Path("artifacts"), help="Output directory")
    parser.add_argument("--epochs", type=int, default=30)
    parser.add_argument("--batch-size", type=int, default=32)
    parser.add_argument("--lr", type=float, default=3e-4)
    parser.add_argument("--model", choices=("bilstm", "transformer", "both"), default="bilstm")
    parser.add_argument("--motion-encoder", type=Path, help="Optional pretrained BiLSTM encoder checkpoint")
    args = parser.parse_args()
    if args.motion_encoder is not None and args.model == "transformer":
        parser.error("--motion-encoder requires the BiLSTM")

    samples = read_manifest(args.manifest)
    if len({sample.signer_id for sample in samples}) < 2:
        raise ValueError("Training requires labeled samples from at least two signers")
    expected_labels = set(range(len(GLOSS_IDS)))
    for sample in samples:
        if sample.label not in expected_labels:
            raise ValueError(f"Unknown label {sample.label} in sample {sample.sample_id}")
        features = np.load(sample.feature_path)
        if features.shape != (SEQUENCE_LENGTH, FEATURE_DIM) or not np.isfinite(features).all():
            raise ValueError(f"Sample {sample.sample_id} must contain finite [{SEQUENCE_LENGTH}, {FEATURE_DIM}] features")
    train_samples, validation_samples = signer_split(samples)
    for name, partition in (("training", train_samples), ("validation", validation_samples)):
        missing = expected_labels - {sample.label for sample in partition}
        if missing:
            raise ValueError(f"Signer-disjoint {name} split is missing: {', '.join(GLOSS_IDS[i] for i in sorted(missing))}")

    train_loader, validation_loader = make_loaders(
        train_samples=train_samples,
        test_samples=validation_samples,
        batch_size=args.batch_size,
    )

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    args.outdir.mkdir(parents=True, exist_ok=True)

    model_results = {}
    best_model_name = ""
    best_score = -1.0
    best_state = None
    model_names = ("bilstm", "transformer") if args.model == "both" else (args.model,)
    for name in model_names:
        model = build_model(name, FEATURE_DIM, len(GLOSS_IDS)).to(device)
        if name == "bilstm" and args.motion_encoder is not None:
            encoder = torch.load(args.motion_encoder, map_location="cpu", weights_only=True)
            model.lstm.load_state_dict(encoder)
        metrics, state = run_training(
            model=model,
            train_loader=train_loader,
            validation_loader=validation_loader,
            device=device,
            epochs=args.epochs,
            lr=args.lr,
        )
        model_results[name] = metrics
        if metrics["top1"] > best_score:
            best_model_name = name
            best_score = metrics["top1"]
            best_state = state

    if best_state is None:
        raise RuntimeError("No winning model captured")

    weights_path = args.outdir / f"{best_model_name}_best.pt"
    torch.save(best_state, weights_path)
    report = {
        "winner": best_model_name,
        "metrics": model_results,
        "weights_path": weights_path.name,
        "sequence_length": SEQUENCE_LENGTH,
        "feature_dim": FEATURE_DIM,
        "gloss_ids": GLOSS_IDS,
        "split": "signer_independent_group_shuffle",
        "training_signer_ids": sorted({s.signer_id for s in train_samples}),
        "validation_signer_ids": sorted({s.signer_id for s in validation_samples}),
        "bilstm_motion_pretrained": args.motion_encoder is not None,
    }
    (args.outdir / "training_report.json").write_text(
        json.dumps(report, indent=2),
        encoding="utf-8",
    )
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
