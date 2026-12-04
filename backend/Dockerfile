FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    GOFLOW_DATA_DIR=/var/data

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# The Studio router imports the generation, ComfyUI, workflow, character,
# reference-analysis and rendering modules. Copy the complete runtime package,
# not only main.py, or the production container fails during application import.
COPY *.py ./
COPY workflows/ ./workflows/

RUN mkdir -p /var/data && chown -R 10001:10001 /var/data
USER 10001:10001

EXPOSE 10000
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:10000/health', timeout=3)"
CMD ["sh", "-c", "uvicorn main:app --host 0.0.0.0 --port ${PORT:-10000}"]
