FROM python:3.12.8-slim-bookworm AS builder

WORKDIR /build
COPY app.py .
RUN python -m py_compile app.py

FROM python:3.12.8-slim-bookworm AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

RUN groupadd --gid 10001 appgroup && \
    useradd --uid 10001 --gid appgroup --shell /usr/sbin/nologin --no-create-home appuser

WORKDIR /app
COPY --from=builder --chown=appuser:appgroup /build/app.py ./app.py

USER appuser
EXPOSE 8080

CMD ["python", "app.py"]
