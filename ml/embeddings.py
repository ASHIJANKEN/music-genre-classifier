"""CLAP audio/text embedding extraction (PyTorch, via HuggingFace transformers)."""

from __future__ import annotations

from pathlib import Path

import librosa
import numpy as np
import torch
from transformers import ClapModel, ClapProcessor

DEFAULT_MODEL_ID = "laion/larger_clap_music"
TARGET_SAMPLE_RATE = 48000


class ClapEmbedder:
    def __init__(self, model_id: str = DEFAULT_MODEL_ID, device: str | None = None):
        self.device = device or ("cuda" if torch.cuda.is_available() else "cpu")
        self.processor = ClapProcessor.from_pretrained(model_id)
        self.model = ClapModel.from_pretrained(model_id).to(self.device).eval()

    @torch.no_grad()
    def embed_text(self, texts: list[str]) -> np.ndarray:
        inputs = self.processor(text=texts, return_tensors="pt", padding=True)
        inputs = {k: v.to(self.device) for k, v in inputs.items()}
        text_outputs = self.model.text_model(
            input_ids=inputs["input_ids"], attention_mask=inputs.get("attention_mask")
        )
        pooled = _mean_pool(text_outputs.last_hidden_state, inputs["attention_mask"])
        features = self.model.text_projection(pooled).cpu().numpy()
        return _normalize(features)

    @torch.no_grad()
    def embed_audio_file(
        self,
        path: str | Path,
        segment_seconds: float = 10.0,
        num_segments: int = 3,
    ) -> np.ndarray:
        waveform, _ = librosa.load(str(path), sr=TARGET_SAMPLE_RATE, mono=True)
        segments = _extract_segments(waveform, TARGET_SAMPLE_RATE, segment_seconds, num_segments)
        inputs = self.processor(audios=segments, sampling_rate=TARGET_SAMPLE_RATE, return_tensors="pt")
        inputs = {k: v.to(self.device) for k, v in inputs.items()}
        features = _unwrap(self.model.get_audio_features(**inputs)).cpu().numpy()
        return _normalize(features.mean(axis=0, keepdims=True))[0]


def _unwrap(output: torch.Tensor) -> torch.Tensor:
    """Some transformers versions return BaseModelOutputWithPooling instead of a
    plain tensor from get_*_features, with the embedding in .pooler_output."""
    return output.pooler_output if hasattr(output, "pooler_output") else output


def _mean_pool(last_hidden_state: torch.Tensor, attention_mask: torch.Tensor) -> torch.Tensor:
    """ClapModel.get_text_features() pools via the RoBERTa NSP-style pooler_output
    (dense+tanh of the BOS token), which is near-degenerate for this checkpoint --
    cosine similarity between unrelated sentences comes out >0.999. Mean-pooling
    over valid (non-padding) tokens is what the text tower actually differentiates
    on, so we bypass get_text_features and pool+project manually."""
    mask = attention_mask.unsqueeze(-1).to(last_hidden_state.dtype)
    return (last_hidden_state * mask).sum(1) / mask.sum(1).clamp(min=1e-9)


def _normalize(vectors: np.ndarray) -> np.ndarray:
    norms = np.linalg.norm(vectors, axis=-1, keepdims=True)
    return vectors / np.clip(norms, a_min=1e-12, a_max=None)


def _extract_segments(
    waveform: np.ndarray, sr: int, segment_seconds: float, num_segments: int
) -> list[np.ndarray]:
    """Take evenly-spaced fixed-length windows so long tracks aren't reduced to their intro."""
    segment_len = int(segment_seconds * sr)
    if len(waveform) <= segment_len:
        return [np.pad(waveform, (0, segment_len - len(waveform)))]

    usable_span = len(waveform) - segment_len
    if num_segments == 1:
        starts = [usable_span // 2]
    else:
        starts = [int(i * usable_span / (num_segments - 1)) for i in range(num_segments)]

    return [waveform[s : s + segment_len] for s in starts]
