"""EDM subgenre classification using Essentia's pretrained discogs-effnet
embeddings + genre_discogs400 classification head.

Linux/WSL only (Essentia has no Windows PyPI distribution). Run under the
WSL venv: `server/app/.venv-wsl`.

genre_discogs400 predicts all 400 Discogs styles across every top-level
genre (Jazz, Hip Hop, Rock, ...). For this app we only care about the
"Electronic---*" styles, so predictions are restricted to those before
picking a primary genre.
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from essentia.standard import MonoLoader, TensorflowPredict2D, TensorflowPredictEffnetDiscogs

MODELS_DIR = Path(__file__).parent / "essentia_models"
EMBEDDING_MODEL_PATH = MODELS_DIR / "discogs-effnet-bs64-1.pb"
CLASSIFIER_MODEL_PATH = MODELS_DIR / "genre_discogs400-discogs-effnet-1.pb"
CLASSIFIER_LABELS_PATH = MODELS_DIR / "genre_discogs400-discogs-effnet-1.json"

SAMPLE_RATE = 16000
ELECTRONIC_PREFIX = "Electronic---"


class GenreClassifier:
    def __init__(self) -> None:
        self.classes: list[str] = json.loads(CLASSIFIER_LABELS_PATH.read_text())["classes"]
        self.electronic_indices = [i for i, c in enumerate(self.classes) if c.startswith(ELECTRONIC_PREFIX)]

        self.embedding_model = TensorflowPredictEffnetDiscogs(
            graphFilename=str(EMBEDDING_MODEL_PATH), output="PartitionedCall:1"
        )
        self.classifier_model = TensorflowPredict2D(
            graphFilename=str(CLASSIFIER_MODEL_PATH),
            input="serving_default_model_Placeholder",
            output="PartitionedCall:0",
        )

    def embed(self, path: str) -> np.ndarray:
        """1280-dim discogs-effnet embedding, averaged over the track's patches."""
        audio = MonoLoader(filename=path, sampleRate=SAMPLE_RATE, resampleQuality=4)()
        return self.embedding_model(audio).mean(axis=0)

    def classify(self, path: str, top_k: int = 5) -> dict:
        """Matches the CloudAPIClassifier response shape expected by the Flutter app:
        {"primary_genre": str, "confidences": {label: float, ...}}, restricted to and
        stripped of the "Electronic---" prefix.
        """
        audio = MonoLoader(filename=path, sampleRate=SAMPLE_RATE, resampleQuality=4)()
        embeddings = self.embedding_model(audio)
        predictions = self.classifier_model(embeddings).mean(axis=0)

        electronic_scores = {
            self.classes[i][len(ELECTRONIC_PREFIX):]: float(predictions[i]) for i in self.electronic_indices
        }
        top = dict(sorted(electronic_scores.items(), key=lambda kv: kv[1], reverse=True)[:top_k])
        primary_genre = next(iter(top))
        return {"primary_genre": primary_genre, "confidences": top}
