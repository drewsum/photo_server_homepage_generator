# The generator image. Actions builds it and pushes it to
# ghcr.io/drewsum/photo_server_homepage_generator (.github/workflows/release.yml); the
# Portainer stack (deploy/portainer-compose.yml) runs it next to an nginx that serves the page.
FROM python:3.12-slim-bookworm

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY photo_server_homepage_generator.py ./
COPY templates/ templates/

ARG GIT_SHA=dev
ENV GIT_SHA=$GIT_SHA

# /output holds index.html. Owned by the app user so a new named volume mounted there starts
# out writable by it (Docker copies the ownership into the empty volume).
RUN useradd --system --uid 10001 homepage && mkdir /output && chown homepage /output
USER homepage

# Stay running and regenerate nightly. `docker run <image> python
# photo_server_homepage_generator.py` generates once and exits.
CMD ["python", "photo_server_homepage_generator.py", "--schedule"]
