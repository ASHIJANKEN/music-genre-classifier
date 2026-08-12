"""Polls watch/incoming/ for audio files dropped by server_windows.py,
classifies each with GenreClassifier, and writes the result to
watch/outgoing/<request_id>.json.

Must run inside WSL (Essentia has no Windows build, see README.md). Pairs
with server_windows.py, which runs natively on Windows and relays LAN
requests through this shared watch/ directory (avoids WSL2 NAT/firewall
issues with exposing the WSL-side server directly to the LAN).

Usage (inside WSL):
    TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 .venv-wsl/bin/python watcher.py
"""

from __future__ import annotations

import json
import time
import traceback
from pathlib import Path

from genre_classifier import GenreClassifier

WATCH_DIR = Path(__file__).parent / "watch"
INCOMING_DIR = WATCH_DIR / "incoming"
OUTGOING_DIR = WATCH_DIR / "outgoing"
HEARTBEAT_PATH = WATCH_DIR / "heartbeat"
POLL_INTERVAL_SECONDS = 0.25


def _write_atomic(path: Path, content: str) -> None:
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    tmp_path.write_text(content, encoding="utf-8")
    tmp_path.replace(path)


def _process(classifier: GenreClassifier, audio_path: Path) -> None:
    request_id = audio_path.stem
    try:
        result = classifier.classify(str(audio_path))
    except Exception as exc:  # noqa: BLE001 - reported to the HTTP caller, not raised here
        result = {"error": f"{type(exc).__name__}: {exc}"}
        traceback.print_exc()
    finally:
        audio_path.unlink(missing_ok=True)
    _write_atomic(OUTGOING_DIR / f"{request_id}.json", json.dumps(result))


def watch(classifier: GenreClassifier) -> None:
    INCOMING_DIR.mkdir(parents=True, exist_ok=True)
    OUTGOING_DIR.mkdir(parents=True, exist_ok=True)
    print(f"Watching {INCOMING_DIR}")

    while True:
        HEARTBEAT_PATH.write_text(str(time.time()))
        # server_windows.py writes new files as *.tmp and atomically renames
        # them, so anything without a .tmp suffix here is complete.
        for audio_path in sorted(INCOMING_DIR.glob("*")):
            if audio_path.suffix == ".tmp":
                continue
            _process(classifier, audio_path)
        time.sleep(POLL_INTERVAL_SECONDS)


def main() -> None:
    print("Loading GenreClassifier...")
    classifier = GenreClassifier()
    watch(classifier)


if __name__ == "__main__":
    main()
