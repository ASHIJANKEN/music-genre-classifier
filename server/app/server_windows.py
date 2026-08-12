"""HTTP server exposing GenreClassifier to the Flutter app's CloudAPIClassifier,
running natively on Windows (no ML here).

Essentia has no Windows build, so the actual classification still runs
inside WSL via watcher.py. This process just accepts the LAN upload, drops
the audio into watch/incoming/, and polls watch/outgoing/ for the result
watcher.py writes back. Running the LAN-facing HTTP server on Windows
rather than WSL means LAN clients only need the normal Windows Firewall
app-allow prompt for a native process, sidestepping WSL2 mirrored
networking and the Windows network profile (Public/Private) blocking
inbound connections to a WSL-hosted server (see README.md).

Usage (Windows, in server/app/.venv):
    .venv\\Scripts\\uvicorn server_windows:app --host 0.0.0.0 --port 8000
"""

from __future__ import annotations

import asyncio
import json
import os
import time
import uuid
from pathlib import Path

from fastapi import FastAPI, File, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware

WATCH_DIR = Path(__file__).parent / "watch"
INCOMING_DIR = WATCH_DIR / "incoming"
OUTGOING_DIR = WATCH_DIR / "outgoing"
HEARTBEAT_PATH = WATCH_DIR / "heartbeat"

RESULT_POLL_INTERVAL_SECONDS = 0.25
RESULT_TIMEOUT_SECONDS = 60
HEARTBEAT_STALE_SECONDS = 5

# Optional shared-secret check. Unset by default since the intended use case
# is a trusted LAN; set API_TOKEN before deploying somewhere less trusted.
API_TOKEN = os.environ.get("API_TOKEN")

app = FastAPI(title="Music Genre Classifier API (Windows relay)")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.on_event("startup")
def _ensure_dirs() -> None:
    INCOMING_DIR.mkdir(parents=True, exist_ok=True)
    OUTGOING_DIR.mkdir(parents=True, exist_ok=True)


def _check_auth(authorization: str | None) -> None:
    if API_TOKEN is None:
        return
    if authorization != f"Bearer {API_TOKEN}":
        raise HTTPException(status_code=401, detail="invalid or missing token")


def _watcher_alive() -> bool:
    if not HEARTBEAT_PATH.exists():
        return False
    try:
        last_beat = float(HEARTBEAT_PATH.read_text())
    except (OSError, ValueError):
        return False
    return (time.time() - last_beat) < HEARTBEAT_STALE_SECONDS


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "model_loaded": _watcher_alive()}


@app.post("/classify")
async def classify(
    audio: UploadFile = File(...),
    authorization: str | None = Header(default=None),
) -> dict:
    _check_auth(authorization)
    if not _watcher_alive():
        raise HTTPException(status_code=503, detail="watcher.py is not running in WSL")

    request_id = uuid.uuid4().hex
    suffix = Path(audio.filename or "").suffix or ".audio"
    final_path = INCOMING_DIR / f"{request_id}{suffix}"
    tmp_path = final_path.with_suffix(final_path.suffix + ".tmp")

    data = await audio.read()
    tmp_path.write_bytes(data)
    tmp_path.replace(final_path)  # atomic rename: watcher never sees a partial file

    result_path = OUTGOING_DIR / f"{request_id}.json"
    deadline = time.monotonic() + RESULT_TIMEOUT_SECONDS
    try:
        while time.monotonic() < deadline:
            if result_path.exists():
                result = json.loads(result_path.read_text(encoding="utf-8"))
                if "error" in result:
                    raise HTTPException(status_code=500, detail=result["error"])
                return result
            await asyncio.sleep(RESULT_POLL_INTERVAL_SECONDS)

        raise HTTPException(status_code=504, detail="classification timed out")
    finally:
        final_path.unlink(missing_ok=True)
        result_path.unlink(missing_ok=True)
