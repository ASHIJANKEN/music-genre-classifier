# Music Genre Classifier

A Flutter app that identifies the genre of a music file using a Python inference server, and displays the result with per-genre confidence scores.

## How it works

1. The user picks an audio file on their phone/desktop/browser (`file_picker`).
2. The app uploads it to an inference server over HTTP (`POST /classify`).
3. The server runs [Essentia](https://essentia.upf.edu/)'s pretrained `discogs-effnet` embedding model followed by the `genre_discogs400` classification head, filters the result down to the `Electronic---*` subset of the Discogs taxonomy (25 classes), and returns the top 5 genres with confidence scores as JSON.
4. The app renders the primary genre and a ranked list of predictions.

There is no on-device model; all inference happens server-side. The server URL (and optional API key) is configured from within the app via the settings sheet and persisted locally.

## Project structure

```
lib/            Flutter app (single-screen UI, provider-based state management)
server/app/     FastAPI inference server (Essentia-based), deployable to Cloud Run
server/eval/    Accuracy evaluation script against local reference audio
SPEC.md         Detailed technical spec of the current implementation
```

## Getting started (Flutter app)

```bash
flutter pub get
flutter run
```

On first launch, open the settings sheet (gear icon) and point it at a running inference server (see below).

## Running the inference server

The server depends on `essentia-tensorflow`, which has no Windows pip distribution, so it only runs on Linux/WSL2 or as a Docker container (including Cloud Run). See [server/README.md](server/README.md) for full setup instructions, including:

- Local development under WSL2
- A Windows-relay + WSL-watcher setup for exposing the server on your home LAN
- Deploying the server to Google Cloud Run

## Machine learning approach

The current classifier reuses Essentia's pretrained models as-is (no fine-tuning); accuracy on a small local benchmark is 41.7% top-1 / 83.3% top-3. Per [CLAUDE.md](CLAUDE.md), any future model training in this repo should use PyTorch, with pretrained TensorFlow-based extractors like Essentia allowed only as fixed feature extractors underneath a PyTorch (or scikit-learn) classification head.

## Known limitations

See [SPEC.md](SPEC.md) for a full write-up. Notable ones:

- The server has no built-in auth by default; deployments exposed beyond a trusted LAN should set `API_TOKEN`.
- Genre labels come entirely from the Discogs taxonomy used by `genre_discogs400`; custom genre distinctions (e.g. "Afro Techno") aren't representable without training a custom head.
- No automated tests beyond a single Flutter smoke test.

## License

Copyright (C) 2026 ASHIJANKEN

This repository is licensed under the [GNU Affero General Public License v3.0](LICENSE) (AGPLv3), matching the requirement of its `essentia-tensorflow` server dependency (see below).

## Licensing (important — third-party dependency)

The server (`server/app/`, `server/eval/`) depends on **Essentia**, which is licensed under **AGPLv3** for non-commercial use; commercial use requires a separate proprietary license from the Music Technology Group (UPF) (`mtg-info@upf.edu`). See [essentia.upf.edu/licensing_information.html](https://essentia.upf.edu/licensing_information.html).

The pretrained model weights it downloads (`discogs-effnet`, `genre_discogs400`, not committed to this repo) are separately licensed under **CC BY-NC-ND 4.0** — non-commercial, no derivatives, attribution required.

Practical implications:

- This project cannot be used commercially as-is, regardless of what license is applied to this repository's own code — the model weights alone rule that out.
- Because the server links against an AGPLv3 library and (when deployed, e.g. to Cloud Run) offers it as a network service, AGPLv3's "Affero" clause requires that anyone interacting with the service be able to obtain the corresponding source of the running server code.
- Essentia may also pull in third-party (L)GPL dependencies that UPF cannot relicense; check those individually before any commercial use.
