# OC (OpenCode) + llmfit fallback

This repo contains an installer that:

- installs OpenCode (curl installer + npm `@opencode/cli`)
- installs [llmfit](https://github.com/AlexsJones/llmfit) to pick a hardware-fit local coding model
- configures an OpenCode fallback model (Ollama tag) selected by llmfit
- installs an `opencode` wrapper that auto-retries `opencode run ...` with the local fallback when token/quota/rate-limit/billing errors are detected

## Install (local machine)

```bash
bash install.sh
```

Options:

```bash
bash install.sh --local
bash install.sh --skip-opencode
bash install.sh --skip-llmfit
bash install.sh --skip-ollama
bash install.sh --skip-wrapper
bash install.sh --model qwen2.5-coder:7b
bash install.sh --dry-run
```

## Docker

Build:

```bash
docker build -t opencode-llmfit .
```

Run (OpenCode web/API server):

```bash
docker run --rm -p 4096:4096 opencode-llmfit
```

Then open `http://localhost:4096`.

The container runs `opencode serve --hostname 0.0.0.0 --port $PORT` by default.

## Deploy to Render.com

This repo includes:

- `terminal/Dockerfile` + `terminal/start.sh` + `terminal/server.js` (web terminal + noVNC desktop)
- `Dockerfile` + `docker-entrypoint.sh` (OpenCode web/API-only image)
- `render.yaml` (Render Blueprint)

### Option 1: Blueprint (recommended)

1. Push this repo to GitHub.
2. In Render, create a new **Blueprint** instance and select this repo.
3. Render provisions the `xterm-web-terminal` Docker web service from `render.yaml`.

### What gets deployed (default)

`xterm-web-terminal` serves a single web app (Render `$PORT`) with:
- **xterm.js + node-pty** terminal over **WebSocket** (`/ws`)
- **noVNC** desktop UI (`/desktop`, proxied via `/websockify`) backed by Xvfb + x11vnc + websockify + fluxbox
- `opencode` + `llmfit` installed in the image for use inside the terminal
- best-effort llmfit fallback config generation on startup (`SETUP_LLMFIT_FALLBACK=1`, no Ollama pull/start)

### Option 2: Manual Web Service

- Environment: **Docker**
- Dockerfile path: `./terminal/Dockerfile`
- Docker build context: repo root (`.`) (matches `render.yaml`)
- Health check path: `/healthz`
- Port: Render injects `PORT` automatically (container listens on it)

### Notes for Render

- `ENABLE_NOVNC=1` enables the desktop stack; set `0` to run terminal-only.
- The container prepares llmfit fallback config/metadata on startup (`SETUP_LLMFIT_FALLBACK=1`).
- Ollama is **not** started/pulled in the container by default (keeps deploy lightweight).
- To force a specific fallback model tag at deploy time, set `LLMFIT_FALLBACK_MODEL_TAG` (e.g. `qwen2.5-coder:1.5b`).
- Add provider API keys (if needed) as Render environment variables in the dashboard (do not commit secrets).
