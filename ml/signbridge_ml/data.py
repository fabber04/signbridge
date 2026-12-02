from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

import numpy as np
import torch
from sklearn.model_selection import GroupShuffleSplit
from torch.utils.data import DataLoader, Dataset


@dataclass(frozen=True)
class SampleMeta:
    sample_id: str
    signer_id: str
    label: int
    feature_path: Path


class SequenceDataset(Dataset):
    def __init__(self, samples: list[SampleMeta]):
        self.samples = samples

    def __len__(self) -> int:
        return len(self.samples)

    def __getitem__(self, idx: int) -> tuple[torch.Tensor, torch.Tensor]:
        meta = self.samples[idx]
        features = np.load(meta.feature_path).astype(np.float32)
        return torch.from_numpy(features), torch.tensor(meta.label, dtype=torch.long)


def read_manifest(path: Path) -> list[SampleMeta]:
    rows = json.loads(path.read_text(encoding="utf-8"))
    samples: list[SampleMeta] = []
    for row in rows:
        samples.append(
            SampleMeta(
                sample_id=row["sample_id"],
                signer_id=row["signer_id"],
                label=int(row["label"]),
                feature_path=(path.parent / row["feature_path"]).resolve(),
            )
        )
    return samples


def signer_split(
    samples: Iterable[SampleMeta],
    test_size: float = 0.2,
    random_state: int = 42,
) -> tuple[list[SampleMeta], list[SampleMeta]]:
    sample_list = list(samples)
    groups = [s.signer_id for s in sample_list]
    x = np.arange(len(sample_list))
    splitter = GroupShuffleSplit(
        n_splits=1,
        test_size=test_size,
        random_state=random_state,
    )
    train_idx, test_idx = next(splitter.split(x, groups=groups))
    train_samples = [sample_list[i] for i in train_idx]
    test_samples = [sample_list[i] for i in test_idx]
    return train_samples, test_samples


def make_loaders(
    train_samples: list[SampleMeta],
    test_samples: list[SampleMeta],
    batch_size: int = 32,
) -> tuple[DataLoader, DataLoader]:
    train_ds = SequenceDataset(train_samples)
    test_ds = SequenceDataset(test_samples)
    train_loader = DataLoader(train_ds, batch_size=batch_size, shuffle=True)
    test_loader = DataLoader(test_ds, batch_size=batch_size, shuffle=False)
    return train_loader, test_loader

