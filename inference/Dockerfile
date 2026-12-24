# Diwan reading service (Kraken + PP-OCRv6 on CPU).
# The two model files are not in Git: put them in models/ before building (see README.md).
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
RUN apt-get update && apt-get install -y --no-install-recommends libgl1 libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
RUN pip install torch torchvision --index-url https://download.pytorch.org/whl/cpu
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app.py khassida_lines.py ./
COPY models/ models/

# Cloud Run sets PORT=8080 itself; Hugging Face Spaces expect 7860
ENV PORT=7860
EXPOSE 7860
RUN useradd -m reader
USER reader
CMD ["sh", "-c", "uvicorn app:app --host 0.0.0.0 --port ${PORT}"]
