from __future__ import annotations

import argparse
import json
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from extract_landmarks import extract_sequence
from signbridge_ml.features import GLOSS_IDS


def prepare_dataset(annotations: Path, model: Path, output: Path) -> None:
    rows = json.loads(annotations.read_text(encoding="utf-8-sig"))
    if not isinstance(rows, list) or not rows:
        raise ValueError("Provide a nonempty JSON array of reviewed segments")
    if output.exists():
        raise FileExistsError(f"Choose a new dataset directory: {output}")

    output.parent.mkdir(parents=True, exist_ok=True)
    manifest = []
    sample_ids = set()
    with TemporaryDirectory(dir=output.parent) as staging:
        dataset = Path(staging) / "dataset"
        (dataset / "features").mkdir(parents=True)
        for index, row in enumerate(rows, start=1):
            try:
                sample_id = row["sample_id"].strip()
                signer_id = row["signer_id"].strip()
                if not sample_id or not signer_id or sample_id in sample_ids:
                    raise ValueError("Provide a unique sample ID and a pseudonymous signer ID")
                label = GLOSS_IDS.index(row["gloss_id"])
                video = annotations.parent / row["video"]
                features = extract_sequence(video, model, float(row["start"]), float(row["duration"]))
                feature_path = f"features/{index:05d}.npy"
                np.save(dataset / feature_path, features)
            except (KeyError, AttributeError, TypeError, ValueError, OSError) as error:
                raise ValueError(f"Annotation row {index}: {error}") from error
            sample_ids.add(sample_id)
            manifest.append(dict(sample_id=sample_id, signer_id=signer_id, label=label, feature_path=feature_path))

        (dataset / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        dataset.rename(output)
    print(f"Prepared {len(manifest)} samples in {output / 'manifest.json'}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Prepare a SignBridge feature dataset from reviewed video segments")
    parser.add_argument("--annotations", type=Path, required=True)
    parser.add_argument("--model", type=Path, required=True, help="MediaPipe Holistic .task bundle")
    parser.add_argument("--output", type=Path, required=True, help="New dataset directory")
    args = parser.parse_args()
    prepare_dataset(args.annotations, args.model, args.output)


if __name__ == "__main__":
    main()
