# eLO Build & Run Local Guide (Manual)

This guide shows how to build and run **eLO** locally (web terminal + optional noVNC desktop + ttyd), verify it works, and troubleshoot common issues.

## What you get

When running, eLO serves everything on one HTTP port (default `3000`):

| URL | What it is |
|---|---|
| `http://localhost:3000/` | xterm.js terminal (WebSocket `/ws` -> node-pty -> `/bin/bash`) |
| `http://localhost:3000/ttyd/` | ttyd web terminal (proxied to local ttyd) |
| `http://localhost:3000/novnc.html` | noVNC desktop UI (WebSocket `/websockify` -> VNC TCP 5900) |
| `http://localhost:3000/desktop` | Desktop redirect/entry (noVNC) |
| `http://localhost:3000/healthz` | Health/readiness JSON (`novnc`, `vncReady`, `ttydReady`, etc.) |
| `POST http://localhost:3000/api/exec` | Authenticated exec bridge (for WPTerm/Pantheon integration) |

## Prerequisites

### For local Node.js run (terminal / API)
- **Node.js 20+** (repo uses `node:20` in Docker)
- **npm**
- Python/make/g++ toolchain for `node-pty` native build (Linux: `build-essential python3`; macOS: Xcode CLT)
- Linux/macOS shell environment (`/bin/bash`)

Check:
```bash
node -v
npm -v
python3 --version
```

### For full desktop (noVNC) locally
You need X/VNC components (the Docker image includes them). On a Linux host:
- `Xvfb`, `x11vnc`, `fluxbox`, `xterm`, `novnc`/`websockify` (or use Docker, recommended)

### For Docker run (easiest full stack)
- Docker (or compatible runtime)

## Option A — Build & run locally with Node.js (recommended for dev)

### 1) Install dependencies
From the repo root:
```bash
npm install
```

This installs server deps including `node-pty` (native module) and TypeScript.

### 2) Build
```bash
npm run build
```

This compiles `server/*.ts` to `dist/` (`tsconfig.json`).

### 3) Run
```bash
PORT=3000 npm start
```

`npm start` runs `node dist/pty-server.js`.

Open:
- http://localhost:3000/ (xterm.js terminal)

### 4) Verify
```bash
curl -sS http://localhost:3000/healthz
```
Expected JSON (values depend on enabled backends), e.g.:
```json
{"ok":true,"novnc":false,"vncReady":false,"ttydReady":false,...}
```

For the terminal UI, open `/` in a browser and confirm a shell prompt appears.

### Terminal-only local mode (no desktop/ttyd)
If you don't have Xvfb/x11vnc/ttyd installed locally:
```bash
ENABLE_NOVNC=0 ENABLE_TTYD=0 PORT=3000 npm start
```
This runs the web terminal (`/` + `/ws`) without desktop/ttyd backends.

## Option B — Run locally with Docker (full stack: terminal + ttyd + noVNC)

This is the easiest way to get the full desktop (Xvfb + fluxbox + x11vnc + noVNC) and ttyd locally.

### 1) Build the image
From the repo root (important: build context is `.`):
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
```

(There is also a root `Dockerfile` kept in sync; `terminal/Dockerfile` is the one referenced by `render.yaml`.)

### 2) Run the container
```bash
docker run --rm -p 3000:3000 --name elo-terminal elo-terminal
```

### 3) Open & verify
- Terminal (xterm.js): http://localhost:3000/
- ttyd: http://localhost:3000/ttyd/
- noVNC desktop: http://localhost:3000/novnc.html
- Health: http://localhost:3000/healthz

Check health:
```bash
curl -sS http://localhost:3000/healthz
```
Wait until `"vncReady": true` (desktop) and/or `"ttydReady": true` on cold start.

### 4) Stop
```bash
docker stop elo-terminal
```
(or Ctrl+C if running in foreground)

## Option C — Docker with custom env / persistent data

```bash
docker run --rm -p 3000:3000 \
  -e PORT=3000 \
  -e ENABLE_NOVNC=1 \
  -e ENABLE_TTYD=1 \
  -e SCREEN_RESOLUTION=1280x800 \
  -e SCREEN_DEPTH=24 \
  -v "$(pwd)/data:/data" \
  --name elo-terminal \
  elo-terminal
```

Notes:
- `/data` is writable and used for config (`XDG_CONFIG_HOME=/data/config`); mount a volume to persist.
- Container runs as non-root `appuser`.

## Environment variables

| Variable | Default | Purpose |
|---|---:|---|
| `PORT` | `3000` | Public HTTP/WebSocket listen port |
| `ENABLE_NOVNC` | `1` | `0` disables Xvfb/x11vnc/noVNC |
| `ENABLE_TTYD` | `1` | `0` disables ttyd `/ttyd/` |
| `TTYD_HOST` | `127.0.0.1` | ttyd backend host |
| `TTYD_PORT` | `7681` | ttyd backend port (start.sh moves it if it collides with `PORT`) |
| `TTYD_BASE_PATH` | `/ttyd` | ttyd base path (must match proxy) |
| `TTYD_CREDENTIALS` | unset | Optional `user:pass` basic auth for ttyd |
| `TTYD_SHELL` | `/bin/bash -l` | Shell started by ttyd |
| `TTYD_MAX_CLIENTS` | `5` | Max ttyd clients (`0` = unlimited) |
| `TTYD_PING_INTERVAL` | `5` | WebSocket ping interval (seconds) |
| `TTYD_CHECK_ORIGIN` | `0` | `1` enables origin checking |
| `TTYD_READONLY` | `0` | `1` disables ttyd write (`-W` off) |
| `SCREEN_RESOLUTION` | `1280x800` | Xvfb desktop resolution |
| `SCREEN_DEPTH` | `24` | Xvfb color depth |
| `VNC_HOST` | `127.0.0.1` | VNC backend host (kept localhost-only) |
| `VNC_PORT` | `5900` | VNC backend TCP port |
| `VNC_PASS` | unset | Optional VNC password (x11vnc `-rfbauth`); empty => `-nopw` (safe because VNC is localhost-only behind proxy) |
| `NOVNC_DIR` | `/usr/share/novnc` | noVNC static assets dir |

## Local development tips

- Rebuild after TypeScript changes: `npm run build` then restart `npm start`.
- Main entry: `server/pty-server.ts` (builds to `dist/pty-server.js`).
- Frontend static files: `public/`.
- Docker startup/orchestration: `terminal/start.sh`.
- Quick syntax check: `npm run build` (typecheck/compile).

## Troubleshooting

### `npm install` fails on `node-pty`
Install build tools:
```bash
# Debian/Ubuntu
sudo apt-get update && sudo apt-get install -y python3 make g++ build-essential
```
Then retry `npm install`.

### Port already in use
Run on a different port:
```bash
PORT=3001 npm start
```
Or for Docker: `docker run --rm -p 3001:3001 -e PORT=3001 elo-terminal`.

### `/healthz` shows `vncReady: false` or noVNC is blank
- Wait a few seconds on cold start, then reload `/novnc.html`.
- Confirm `ENABLE_NOVNC=1`.
- In Docker, check logs:
  ```bash
  docker logs elo-terminal
  ```
- Inside container, inspect `/tmp/xvfb.log`, `/tmp/x11vnc.log`, `/tmp/fluxbox.log`.

### `/ttyd/` not working
- Confirm `ENABLE_TTYD=1` and `ttyd` binary exists (Docker image installs it).
- Check `/tmp/ttyd.log` in container.
- Ensure `TTYD_BASE_PATH=/ttyd` matches proxy.

### `/novnc.html` returns 404 on a deployed image
The running image is stale. Rebuild/redeploy with the updated Dockerfile (on Render: Manual Deploy, clear build cache).

### Terminal connects but shell exits immediately
Confirm `/bin/bash` exists in the environment and `SHELL=/bin/bash`. Check server logs for node-pty spawn errors.

## Quick smoke test (copy/paste)

```bash
npm install
npm run build
ENABLE_NOVNC=0 ENABLE_TTYD=0 PORT=3000 npm start
# in another shell:
curl -sS http://localhost:3000/healthz
```

For full stack:
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
curl -sS http://localhost:3000/healthz
```
