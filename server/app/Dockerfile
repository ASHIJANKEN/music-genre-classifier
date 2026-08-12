FROM python:3.14-slim

WORKDIR /app

# essentia-tensorflow bundles its own vendored .so files (libtensorflow-*.so
# etc.) dynamically linked against glibc/libstdc++, so this must be a
# Debian-based image, not Alpine/musl. ffmpeg is needed because MonoLoader
# decodes mp3 (the format the app actually uploads); curl is needed for the
# model-download step below.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ffmpeg curl \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Models are gitignored and not committed, so fetch them at build time
# (mirrors README.md's setup instructions) rather than COPYing a possibly
# stale local copy.
RUN mkdir -p essentia_models && \
    curl -sSL -o essentia_models/discogs-effnet-bs64-1.pb \
        https://essentia.upf.edu/models/feature-extractors/discogs-effnet/discogs-effnet-bs64-1.pb && \
    curl -sSL -o essentia_models/discogs-effnet-bs64-1.json \
        https://essentia.upf.edu/models/feature-extractors/discogs-effnet/discogs-effnet-bs64-1.json && \
    curl -sSL -o essentia_models/genre_discogs400-discogs-effnet-1.pb \
        https://essentia.upf.edu/models/classification-heads/genre_discogs400/genre_discogs400-discogs-effnet-1.pb && \
    curl -sSL -o essentia_models/genre_discogs400-discogs-effnet-1.json \
        https://essentia.upf.edu/models/classification-heads/genre_discogs400/genre_discogs400-discogs-effnet-1.json

COPY genre_classifier.py server.py ./

# CUDA_VISIBLE_DEVICES=-1 is kept even for Cloud Run: the deploy config
# attaches no GPU (GPU is an opt-in paid feature there, outside the free
# tier), and essentia-tensorflow's bundled libtensorflow is CPU-only anyway
# (no libcuda/libcudnn in its linked deps), so this just suppresses
# TensorFlow's GPU-search logging with no functional effect either way.
ENV TF_CPP_MIN_LOG_LEVEL=3 \
    CUDA_VISIBLE_DEVICES=-1 \
    PORT=8080

EXPOSE 8080

RUN useradd -m appuser && chown -R appuser:appuser /app
USER appuser

CMD ["python", "server.py"]
