from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class SequenceSample:
    """One landmark sequence and its metadata."""

    features: np.ndarray  # shape: [frames, features]
    label: int
    signer_id: str
    sample_id: str

