# eLO — Web Terminal + noVNC Desktop + OpenCode/llmfit

Browser-accessible Linux shell and desktop, deployable as a single Docker web service on Render.com.

```
Browser
├── index.html   -> xterm.js --WebSocket /ws         ─┐
└── novnc.html   -> noVNC    --WebSocket /websockify ─┤
                                                     ▼
Linux backend host (terminal/Dockerfile)
├── server/pty-server.ts   -> node-pty      -> /bin/bash
└── server/novnc-proxy.ts  -> TCP 5900      -> x11vnc / Xvfb
```

- `server/pty-server.ts`: HTTP + WebSocket (`/ws`) server, spawns `/bin/bash` via `node-pty`.
- `server/novnc-proxy.ts`: WebSocket (`/websockify`) ↔ TCP 5900 tunnel (websockify-compatible) plus `/novnc` static assets and `/desktop`.
- `public/index.html` + `public/client.js`: xterm.js terminal UI.
- `public/novnc.html`: noVNC desktop UI (ES module `RFB` connecting to `/websockify`).
- `terminal/start.sh`: starts Xvfb, fluxbox, x11vnc on TCP 5900, then `node dist/pty-server.js`.
- `install.sh`: installs/configures OpenCode + llmfit local fallback metadata (best-effort at startup).

## Local (Node.js)

```bash
npm install
npm run build
npm start                 # http://localhost:3000  (terminal) and /novnc.html (desktop)
```

For desktop locally, start Xvfb + x11vnc on `:0` / TCP 5900 first, or set `ENABLE_NOVNC=0` for terminal-only mode.

## Docker / Render.com

Build (context = repo root):

```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
```

Open `http://localhost:3000` for the terminal and `http://localhost:3000/novnc.html` for the desktop.

### Render Blueprint (recommended)

`render.yaml` defines the `xterm-web-terminal` Docker web service:
- Dockerfile path: `./terminal/Dockerfile`
- Docker build context: `.` (repo root)
- Health check: `/healthz`
- Port: Render injects `PORT` automatically

Create a new **Blueprint** instance on Render pointing at this GitHub repo.

### Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `PORT` | `3000` | HTTP/WebSocket listen port (Render sets this) |
| `ENABLE_NOVNC` | `1` | Set `0` for terminal-only (no Xvfb/x11vnc) |
| `VNC_HOST` | `127.0.0.1` | VNC backend host for `/websockify` |
| `VNC_PORT` | `5900` | VNC backend TCP port for `/websockify` |
| `NOVNC_DIR` | `/usr/share/novnc` | noVNC static assets directory |
| `SETUP_LLMFIT_FALLBACK` | `1` | Prepare llmfit fallback config on startup |
| `LLMFIT_FALLBACK_MODEL_TAG` | auto | Force a local fallback model tag (e.g. `qwen2.5-coder:1.5b`) |

Add provider API keys (e.g. `OPENAI_API_KEY`) as Render environment variables in the dashboard (never commit secrets).

### Pantheon WordPress + WPTerm bridge

Pantheon (PHP-only) cannot run Docker, Node daemons, WebSockets, or Xvfb/noVNC. To get terminal access from a Pantheon WordPress site, deploy `render.yaml` on Render and install the `wordpress/wp-content/plugins/elo-wpterm-bridge` plugin plus official WPTerm on Pantheon. It forwards WPTerm commands over authenticated HTTPS (`POST /api/exec`, Bearer `ELO_RENDER_TOKEN`) to `server/api-exec.ts` → `node-pty` → `/bin/bash` on Render. See [wordpress/README.md](wordpress/README.md) for the full setup.

### Notes

- Ollama is **not** started/pulled in the container by default (keeps deploy lightweight); fallback config metadata is still generated.
- Legacy standalone OpenCode image remains in `./Dockerfile` + `docker-entrypoint.sh` (`docker build -t opencode-llmfit .`).
- Legacy JS implementation is kept under `terminal/` (`server.js`, `package.json`, `public/`) for reference; the deployed image uses the TypeScript `server/*.ts` build.
