from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
import onnxruntime as ort

from signbridge_ml.data import read_manifest
from signbridge_ml.features import FEATURE_DIM, GLOSS_IDS, SEQUENCE_LENGTH


def evaluate(model: Path, manifest: Path, training_report: Path, threshold: float) -> dict:
    if not math.isfinite(threshold) or not 0 <= threshold <= 1:
        raise ValueError("Confidence threshold must be between 0 and 1")
    report = json.loads(training_report.read_text(encoding="utf-8"))
    try:
        seen_signers = set(report["training_signer_ids"]) | set(report["validation_signer_ids"])
    except KeyError as error:
        raise ValueError("Use a training report that records both signer splits") from error
    samples = read_manifest(manifest)
    overlap = sorted({sample.signer_id for sample in samples} & seen_signers)
    if overlap:
        raise ValueError(f"Evaluation includes signers seen during training or validation: {', '.join(overlap)}")
    n_classes = len(GLOSS_IDS)
    if {sample.label for sample in samples} != set(range(n_classes)):
        raise ValueError("Evaluation must contain examples of all four supported glosses")

    session = ort.InferenceSession(str(model), providers=["CPUExecutionProvider"])
    confusion = np.zeros((n_classes, n_classes), dtype=int)
    by_signer: dict[str, list[bool]] = {}
    top3_hits = accepted = accepted_hits = 0
    for sample in samples:
        features = np.load(sample.feature_path).astype(np.float32)
        if features.shape != (SEQUENCE_LENGTH, FEATURE_DIM) or not np.isfinite(features).all():
            raise ValueError(f"Invalid feature tensor for {sample.sample_id}")
        logits = session.run(["logits"], {"landmark_sequence": features[None]})[0]
        if logits.shape != (1, n_classes) or not np.isfinite(logits).all():
            raise ValueError("Expected four finite logits from the exported model")
        scores = logits[0].astype(np.float64)
        ranking = np.argsort(-scores, kind="stable")
        probabilities = np.exp(scores - scores.max())
        confidence = probabilities.max() / probabilities.sum()
        prediction = int(ranking[0])
        correct = prediction == sample.label
        confusion[sample.label, prediction] += 1
        by_signer.setdefault(sample.signer_id, []).append(correct)
        top3_hits += int(sample.label in ranking[:3])
        accepted += int(confidence >= threshold)
        accepted_hits += int(correct and confidence >= threshold)

    total = len(samples)
    return {
        "sample_count": total,
        "signer_count": len(by_signer),
        "top1": int(confusion.trace()) / total,
        "top3": top3_hits / total,
        "confidence_threshold": threshold,
        "coverage": accepted / total,
        "accepted_top1": accepted_hits / accepted if accepted else None,
        "gloss_order": GLOSS_IDS,
        "confusion_matrix": confusion.tolist(),
        "per_signer": {
            signer: {"sample_count": len(hits), "top1": sum(hits) / len(hits)}
            for signer, hits in sorted(by_signer.items())
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Evaluate the exported model on unseen ZSL signers")
    parser.add_argument("--model", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--training-report", required=True, type=Path)
    parser.add_argument("--threshold", default=0.65, type=float)
    args = parser.parse_args()
    print(json.dumps(evaluate(args.model, args.manifest, args.training_report, args.threshold), indent=2))


if __name__ == "__main__":
    main()
