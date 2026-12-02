from __future__ import annotations

import argparse
import json
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
import onnxruntime as ort
import torch

from signbridge_ml.features import FEATURE_DIM, GLOSS_IDS, SEQUENCE_LENGTH
from signbridge_ml.models import build_model


def main() -> None:
    parser = argparse.ArgumentParser(description="Export winning SignBridge model to ONNX")
    parser.add_argument("--report", type=Path, required=True, help="artifacts/training_report.json path")
    parser.add_argument("--out", type=Path, default=Path("artifacts/signbridge_winner.onnx"))
    args = parser.parse_args()

    report = json.loads(args.report.read_text(encoding="utf-8"))
    if (report.get("sequence_length"), report.get("feature_dim"), report.get("gloss_ids")) != (
        SEQUENCE_LENGTH, FEATURE_DIM, list(GLOSS_IDS)
    ):
        raise ValueError("Run train.py to generate a report matching the app's feature and gloss contract")
    model = build_model(report["winner"], FEATURE_DIM, len(GLOSS_IDS))
    state_path = args.report.parent / report["weights_path"]
    state_dict = torch.load(state_path, map_location="cpu")
    model.load_state_dict(state_dict)
    model.eval()

    example = torch.randn(1, SEQUENCE_LENGTH, FEATURE_DIM, generator=torch.Generator().manual_seed(42))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=args.out.parent) as staging:
        candidate = Path(staging) / args.out.name
        # Disable the fused Transformer path, which the legacy exporter cannot lower.
        torch.backends.mha.set_fastpath_enabled(False)
        torch.onnx.export(
            model,
            example,
            str(candidate),
            input_names=["landmark_sequence"],
            output_names=["logits"],
            opset_version=17,
            dynamo=False,
        )
        with torch.inference_mode():
            expected = model(example).numpy()
        session = ort.InferenceSession(candidate.read_bytes(), providers=["CPUExecutionProvider"])
        actual = session.run(["logits"], {"landmark_sequence": example.numpy()})[0]
        np.testing.assert_allclose(actual, expected, rtol=1e-4, atol=1e-5, equal_nan=False)
        candidate.replace(args.out)
    print(f"Exported ONNX model to {args.out}")


if __name__ == "__main__":
    main()
