"""Zero-shot EDM subgenre classification test using CLAP audio-text similarity.

Checks whether a pretrained CLAP model can already tell subgenres like
Hard Techno / Minimal Techno / Tech House apart from text prompts alone,
before investing in collecting a labeled training set.

Usage:
    python zero_shot_eval.py

Expects:
    reference_audio/<genre_label>/*.{mp3,wav,flac,...}
    A handful of tracks you're confident are correctly labeled, one
    subfolder per subgenre (e.g. reference_audio/hard_techno/*.mp3).

Optional:
    prompts.json  {"hard_techno": "a hard techno track with a distorted, rumbling kick drum", ...}
    Overrides the default "a {genre} track" prompt per label for better discrimination.
"""

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path

import numpy as np

from embeddings import DEFAULT_MODEL_ID, ClapEmbedder

AUDIO_EXTENSIONS = {".mp3", ".wav", ".flac", ".m4a", ".ogg", ".aiff"}


def default_prompt(genre_label: str) -> str:
    return f"a {genre_label.replace('_', ' ')} track"


def load_prompts(reference_dir: Path, prompts_path: Path | None) -> dict[str, str]:
    genre_labels = sorted(p.name for p in reference_dir.iterdir() if p.is_dir())
    if not genre_labels:
        raise SystemExit(
            f"No genre subfolders found under {reference_dir}. "
            "Create one subfolder per subgenre and add a few reference tracks to each."
        )

    overrides: dict[str, str] = {}
    if prompts_path and prompts_path.exists():
        overrides = json.loads(prompts_path.read_text(encoding="utf-8"))

    return {label: overrides.get(label, default_prompt(label)) for label in genre_labels}


def collect_files(reference_dir: Path, genre_labels: list[str]) -> list[tuple[str, Path]]:
    files = []
    for label in genre_labels:
        for path in sorted((reference_dir / label).iterdir()):
            if path.suffix.lower() in AUDIO_EXTENSIONS:
                files.append((label, path))
    return files


def softmax(x: np.ndarray) -> np.ndarray:
    e = np.exp(x - np.max(x))
    return e / e.sum()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--reference-dir", type=Path, default=Path(__file__).parent / "reference_audio")
    parser.add_argument("--prompts", type=Path, default=Path(__file__).parent / "prompts.json")
    parser.add_argument("--model-id", default=DEFAULT_MODEL_ID)
    parser.add_argument("--segment-seconds", type=float, default=10.0)
    parser.add_argument("--num-segments", type=int, default=3)
    args = parser.parse_args()

    prompts = load_prompts(args.reference_dir, args.prompts)
    genre_labels = list(prompts.keys())
    files = collect_files(args.reference_dir, genre_labels)
    if not files:
        raise SystemExit(f"No audio files found under {args.reference_dir}/<genre>/")

    print(f"Loading {args.model_id} ...")
    embedder = ClapEmbedder(model_id=args.model_id)

    print("Text prompts:")
    for label in genre_labels:
        print(f"  {label:<16} \"{prompts[label]}\"")
    text_embeddings = embedder.embed_text([prompts[label] for label in genre_labels])

    print(f"\nEvaluating {len(files)} files...\n")
    header = f"{'file':<40} {'true':<16} {'predicted':<16} {'confidence':<10} result"
    print(header)
    print("-" * len(header))

    correct = 0
    confusion: Counter[tuple[str, str]] = Counter()

    for true_label, path in files:
        audio_embedding = embedder.embed_audio_file(
            path, segment_seconds=args.segment_seconds, num_segments=args.num_segments
        )
        scores = text_embeddings @ audio_embedding
        probs = softmax(scores)
        pred_idx = int(np.argmax(probs))
        pred_label = genre_labels[pred_idx]
        confusion[(true_label, pred_label)] += 1

        is_correct = pred_label == true_label
        correct += is_correct
        mark = "OK" if is_correct else "NG"
        print(f"{path.name:<40} {true_label:<16} {pred_label:<16} {probs[pred_idx]:<10.3f} {mark}")

    accuracy = correct / len(files)
    print(f"\nOverall accuracy: {correct}/{len(files)} ({accuracy:.1%})\n")

    print("Confusion (rows = true label, columns = predicted count):")
    col_width = max(len(label) for label in genre_labels) + 2
    print(" " * 18 + "".join(f"{label:<{col_width}}" for label in genre_labels))
    for true_label in genre_labels:
        row = "".join(f"{confusion.get((true_label, pred), 0):<{col_width}}" for pred in genre_labels)
        print(f"  {true_label:<16}{row}")


if __name__ == "__main__":
    main()
