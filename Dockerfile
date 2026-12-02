# syntax=docker/dockerfile:1

FROM python:3.12-slim AS runtime

ARG INSTALL_NLP=false

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app \
    PATH="/app/.venv/bin:$PATH" \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy

WORKDIR /app

# libgomp1 is required by LightGBM on Linux; audio libraries are installed only when INSTALL_NLP=true.
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 \
    && if [ "$INSTALL_NLP" = "true" ]; then \
        apt-get install -y --no-install-recommends libsndfile1 ffmpeg; \
    fi \
    && rm -rf /var/lib/apt/lists/*

COPY --from=ghcr.io/astral-sh/uv:0.6 /uv /uvx /bin/

RUN addgroup --system appuser && adduser --system --ingroup appuser appuser \
    && chown -R appuser:appuser /app

COPY --chown=appuser:appuser pyproject.toml uv.lock .python-version ./

USER appuser

RUN if [ "$INSTALL_NLP" = "true" ]; then \
        uv sync --frozen --no-dev --no-install-project --no-cache --extra nlp; \
    else \
        uv sync --frozen --no-dev --no-install-project --no-cache; \
    fi

COPY --chown=appuser:appuser src ./src

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD python -c "import os, urllib.request; port = os.environ.get('PORT', '8000'); urllib.request.urlopen(f'http://127.0.0.1:{port}/health', timeout=3)"

CMD ["sh", "-c", "exec uvicorn src.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
