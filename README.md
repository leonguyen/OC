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

- `Dockerfile`
- `docker-entrypoint.sh`
- `render.yaml` (Render Blueprint)

### Option 1: Blueprint (recommended)

1. Push this repo to GitHub.
2. In Render, create a new **Blueprint** instance and select this repo.
3. Render will provision the web service from `render.yaml`.

### Option 2: Manual Web Service

- Environment: **Docker**
- Dockerfile path: `./Dockerfile`
- Health check path: `/`
- Port: Render injects `PORT` automatically (container listens on it)

### Notes for Render

- The container prepares llmfit fallback config/metadata on startup (`SETUP_LLMFIT_FALLBACK=1`).
- Ollama is **not** started/pulled in the container by default (keeps deploy lightweight). The fallback selection/config is still generated.
- To force a specific fallback model tag at deploy time, set `LLMFIT_FALLBACK_MODEL_TAG` (e.g. `qwen2.5-coder:7b`).
- Add provider API keys (if needed) as Render environment variables in the dashboard (do not commit secrets).
