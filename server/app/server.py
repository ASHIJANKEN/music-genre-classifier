"""HTTP server exposing GenreClassifier to the Flutter app's CloudAPIClassifier.

Must run inside WSL or Linux (Essentia has no Windows build, see README.md).
Binds to 0.0.0.0 so a phone on the same LAN can reach it at
http://<PCのIP>:8000, or so a container runtime (e.g. Cloud Run) can route
to it.

Usage (inside WSL, local dev):
    TF_CPP_MIN_LOG_LEVEL=3 CUDA_VISIBLE_DEVICES=-1 \
        .venv-wsl/bin/uvicorn server:app --host 0.0.0.0 --port 8000 --reload

Usage (container, e.g. Cloud Run — see Dockerfile's CMD):
    python server.py
This reads PORT from the environment (Cloud Run injects it; defaults to
8000 to match the local dev command above).
"""

from __future__ import annotations

import os
import tempfile
from pathlib import Path

from fastapi import FastAPI, File, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware

from genre_classifier import GenreClassifier

# Optional shared-secret check. Unset by default since the intended use case
# is a trusted LAN; set API_TOKEN before deploying somewhere less trusted.
API_TOKEN = os.environ.get("API_TOKEN")

app = FastAPI(title="Music Genre Classifier API")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

classifier: GenreClassifier | None = None


@app.on_event("startup")
def load_model() -> None:
    global classifier
    classifier = GenreClassifier()


def _check_auth(authorization: str | None) -> None:
    if API_TOKEN is None:
        return
    if authorization != f"Bearer {API_TOKEN}":
        raise HTTPException(status_code=401, detail="invalid or missing token")


@app.get("/health")
def health() -> dict:
    return {"status": "ok", "model_loaded": classifier is not None}


@app.post("/classify")
async def classify(
    audio: UploadFile = File(...),
    authorization: str | None = Header(default=None),
) -> dict:
    _check_auth(authorization)
    if classifier is None:
        raise HTTPException(status_code=503, detail="model not loaded yet")

    suffix = Path(audio.filename or "").suffix or ".audio"
    data = await audio.read()
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
        tmp.write(data)
        tmp_path = tmp.name

    try:
        return classifier.classify(tmp_path)
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        os.unlink(tmp_path)


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host="0.0.0.0", port=int(os.environ.get("PORT", 8000)))
