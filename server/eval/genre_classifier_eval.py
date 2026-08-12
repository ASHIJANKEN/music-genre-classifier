"""Evaluate GenreClassifier (discogs-effnet + genre_discogs400) against
reference_audio/<folder>/*.

Folder names are mapped to the closest genre_discogs400 label where one
exists (see FOLDER_TO_LABEL below). Folders with no real counterpart in the
Discogs taxonomy (e.g. kawaii_future_base) are evaluated for informational
top-5 output only, not scored for accuracy.
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "app"))
from genre_classifier import GenreClassifier

AUDIO_EXTENSIONS = {".mp3", ".wav", ".flac", ".m4a", ".ogg", ".aiff"}

# Folder name -> expected genre_discogs400 label (post "Electronic---" strip), or
# None if this folder has no real match in the Discogs taxonomy.
FOLDER_TO_LABEL = {
    "techno": "Techno",
    "trance": "Trance",
    "tech_house": "Tech House",
    "electro_house": "Electro House",
    "big_room": None,
    "electro_swing": None,
    "kawaii_future_base": None,
}


def collect_files(reference_dir: Path) -> list[tuple[str, Path]]:
    files = []
    for folder in sorted(p for p in reference_dir.iterdir() if p.is_dir()):
        for path in sorted(folder.iterdir()):
            if path.suffix.lower() in AUDIO_EXTENSIONS:
                files.append((folder.name, path))
    return files


def main() -> None:
    reference_dir = Path(__file__).parent / "reference_audio"
    files = collect_files(reference_dir)
    if not files:
        raise SystemExit(f"No audio files found under {reference_dir}/<genre>/")

    print("Loading models...")
    classifier = GenreClassifier()

    top1_correct = 0
    top3_correct = 0
    scored_total = 0
    header = f"{'file':<45} {'folder':<20} {'expected':<14} {'top-1':<16} {'conf':<8} top1 top3"
    print(f"\n{header}")
    print("-" * len(header))

    for folder, path in files:
        result = classifier.classify(str(path), top_k=5)
        top1 = result["primary_genre"]
        conf = result["confidences"][top1]
        expected = FOLDER_TO_LABEL[folder]

        if expected is None:
            mark1 = mark3 = "--"
        else:
            scored_total += 1
            is_top1 = top1 == expected
            is_top3 = expected in list(result["confidences"].keys())[:3]
            top1_correct += is_top1
            top3_correct += is_top3
            mark1 = "OK" if is_top1 else "NG"
            mark3 = "OK" if is_top3 else "NG"

        expected_str = expected or "(n/a)"
        print(f"{path.name:<45} {folder:<20} {expected_str:<14} {top1:<16} {conf:<8.3f} {mark1:<4} {mark3}")

    if scored_total:
        print(f"\nScored top-1 accuracy: {top1_correct}/{scored_total} ({top1_correct / scored_total:.1%})")
        print(f"Scored top-3 accuracy: {top3_correct}/{scored_total} ({top3_correct / scored_total:.1%})")
    print("Unscored folders (no matching Discogs label) were shown for reference only:")
    print("  " + ", ".join(f for f, label in FOLDER_TO_LABEL.items() if label is None))


if __name__ == "__main__":
    main()
