# Deploying on TrueNAS with Portainer (GitOps)

The server runs the homepage as a Portainer **Git-repository stack** from
`deploy/portainer-compose.yml`, with **GitOps updates** turned on. Nothing is built on the NAS
and there is no TrueNAS cron job: GitHub Actions builds the image and publishes it to GHCR,
and the stack both generates the page (nightly) and serves it.

```
push to main ──► Actions: ci checks ──► build + push ghcr.io/drewsum/photo_server_homepage_generator:sha-<short>
                                          │
                                          └─► commit "deploy: sha-<short> [skip ci]"
                                              (rewrites the image: line in portainer-compose.yml)
                                              and move the deploy branch to it
Portainer polls the deploy branch every 5 min ──► sees the new commit ──► pulls, redeploys
```

Portainer tracks the `deploy` branch, which only ever points at a tag-bump commit, so it never
deploys a commit before its image exists. Don't commit to `deploy` by hand; the release
workflow moves it. (The bump commit also lands on `main`, so pull before branching from it.)

| Service | Purpose |
|---|---|
| `generator` | Generates `index.html` when it starts, then every night at `GENERATE_AT` (local time in `TZ`). A failed run (Immich down, say) is retried every `RETRY_MINUTES` until the next nightly run, and the previous page stays up meanwhile. |
| `web` | `nginx-unprivileged`, serving the generated page read-only on `${WEB_PUBLISH_PORT}` (8030). |

The two share the `site` volume (a Docker named volume, or a host path if you set `SITE_DIR`).

## One-time setup

### 1. Get the first image built

Merge this change to `main` (or run the **release** workflow by hand from the Actions tab).
When it finishes, there is a `deploy` branch and a package at
`https://github.com/drewsum?tab=packages` named `photo_server_homepage_generator`.

### 2. Make sure the package is public

The repository is public, so Portainer can read the stack without credentials. The image
must be public too: open the package (**Your profile → Packages →
photo_server_homepage_generator**) and check that it says *Public*. If it says *Private*, go
to **Package settings → Danger Zone → Change visibility → Public**. That's a one-time
change; later releases keep it.

Then Portainer needs no credentials at all.

<details>
<summary>If the repo or package is ever made private</summary>

- **Git stack:** turn on *Authentication* in the stack, with your GitHub user name and a
  [fine-grained PAT](https://github.com/settings/personal-access-tokens/new) limited to this
  repository with **Contents: Read-only**.
- **Image:** in Portainer, **Registries → Add registry → Custom registry**: URL `ghcr.io`,
  user name your GitHub user, password a classic PAT with only **`read:packages`** (GHCR
  doesn't take fine-grained tokens). Portainer then uses it for every `ghcr.io` pull.

</details>

### 3. Immich API key

In Immich: **Account Settings → API Keys → New API Key**. It needs to read shared links and
asset thumbnails (`sharedLink.read`, `asset.view`), or give it all permissions.

## Creating the stack

In Portainer: **Stacks → Add stack → Repository**.

- Name: `photo-homepage`.
- Repository URL: `https://github.com/drewsum/photo_server_homepage_generator`.
- Reference: `refs/heads/deploy`.
- Authentication: off.
- Compose path: `deploy/portainer-compose.yml`.
- **GitOps updates: on.** Mechanism *Polling*, interval `5m`. Turn **Re-pull image** on and
  **Force redeployment** off.
- Environment variables: the ones below.

Deploy, then check that `generator` and `web` are both running, and in the generator's logs
that the first run ended with the *Completion Summary* and a *Next run* line. The page is at
`http://<truenas-host>:8030`.

## Environment variables

| Variable | Purpose |
|---|---|
| `IMMICH_SERVER` | Base URL of Immich as the NAS reaches it, e.g. `http://192.168.1.10:2283`. Required. |
| `IMMICH_API_KEY` | The Immich API key. Required. |
| `TZ` | Time zone for the schedule and logs, e.g. `America/New_York` (default UTC). |
| `GENERATE_AT` | Time of day to regenerate, 24-hour `HH:MM` (default `03:00`). |
| `RUN_ON_START` | Also generate whenever the container starts, e.g. after a redeploy (default `true`). |
| `RETRY_MINUTES` | Wait before retrying a failed run (default `30`). |
| `SHARE_BASE_URL` | Base of the album links on the page (default `https://photos.drewsum.us/share`). |
| `WEB_PUBLISH_PORT` | Host port for the page (default `8030`; traffic_cop uses 8020). `127.0.0.1:8030` publishes it on loopback only, for a reverse proxy on the host. |
| `SITE_DIR` | Optional host path for the generated site, e.g. `/mnt/drewpool/drewset/photo-server-landing-page`, if something outside the stack also needs the file. Blank: a named volume. The generator takes ownership of that directory (uid 10001) on start; use a dataset with the Generic preset. |
| `HOMEPAGE_IMAGE` | Override the image, e.g. to pin an older `sha-` tag. Normally unset. |
| `HOMEPAGE_MEMORY_LIMIT` | Memory for the generator (default `512m`). |

## Moving over from the cron job

1. Deploy the stack as above and check the page on port 8030.
2. Point whatever serves the public site (the Cloudflare tunnel or reverse proxy) at
   `http://<truenas-host>:8030` instead of the old nginx.
3. Delete the TrueNAS cron job (**System → Advanced Settings → Cron Jobs**) that ran
   `docker run ... photo-home-page-gen`, then remove the old image and the old nginx app:
   `sudo docker image rm photo-home-page-gen`.

If you'd rather keep the old nginx for now, set `SITE_DIR` to
`/mnt/drewpool/drewset/photo-server-landing-page`: the stack then writes the page where that
nginx already looks, and you can switch over later.

## Regenerating now

Restart the `generator` container (Portainer: **Containers → photo-homepage-generator-1 →
Restart**). With `RUN_ON_START=true` it generates right away.

## Health

The generator touches a heartbeat file every minute while it waits; its health check fails if
that goes stale (the process hung). `web` is healthy once it serves the page. A failed
generation run doesn't mark anything unhealthy: it's logged as `Generation failed: ...` and
retried, and the last good page keeps being served.

## Rolling back

Either revert the offending commit on `main` (a new image is built and deployed), or set
`HOMEPAGE_IMAGE=ghcr.io/drewsum/photo_server_homepage_generator:sha-<older>` in the stack's
environment variables and update the stack. Every `sha-` tag stays in GHCR.
