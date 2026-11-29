# photo_server_homepage_generator

Generate and serve a homepage for public Immich shared albums.

## Overview

This package collects public shared album data from an Immich server, builds album metadata
(with film stock and camera links from filmtypes.com), and renders a self-contained HTML
homepage using a Jinja2 template.

On the server it runs as a Portainer stack with two containers: a generator that rebuilds the
page every night, and an nginx that serves it. GitHub Actions builds the image and Portainer
redeploys it automatically (GitOps). See **[docs/deploy-portainer.md](docs/deploy-portainer.md)**
for setup.

## Requirements

- Python 3.9 or higher
- The packages in `requirements.txt`
- An Immich server URL and API key

## Run modes

```bash
# Generate once and exit
python photo_server_homepage_generator.py

# Stay running: generate on start, then every night at GENERATE_AT (local time in TZ)
python photo_server_homepage_generator.py --schedule
```

The container image runs `--schedule` by default.

## Environment variables

Read from the environment, or from a `.env` file for local runs (see `.env.example`):

| Variable | Purpose |
|---|---|
| `IMMICH_SERVER` | Base URL of your Immich server, e.g. `https://immich.example`. Required. |
| `IMMICH_API_KEY` | API key used to authenticate to Immich. Required. |
| `SHARE_BASE_URL` | Base of the album links (default `https://photos.drewsum.us/share`). |
| `OUTPUT_PATH` | Where `index.html` is written (default `/output/index.html`). |
| `GENERATE_AT` | `--schedule` only: time of day to regenerate, `HH:MM` (default `03:00`). |
| `RUN_ON_START` | `--schedule` only: also generate on start (default `true`). |
| `RETRY_MINUTES` | `--schedule` only: wait before retrying a failed run (default `30`). |
| `TZ` | Time zone for the schedule (default `UTC`). |

The page is written atomically (temp file, then rename), so the web server never serves a
partial page and a failed run leaves the previous page in place.

## Local development

```bash
python -m pip install -r requirements.txt -r requirements-dev.txt
python -m pip install -e .
cp .env.example .env   # then fill in IMMICH_SERVER and IMMICH_API_KEY
python photo_server_homepage_generator.py
```

Run the checks CI runs:

```bash
ruff check .
ruff format --check .
python -m pytest
```

## Template

The package expects a Jinja2 template at `templates/template.html`.
The template receives `input_data` with:

- `album_data` — a list of album dictionaries
- `date` — the homepage generation timestamp
