# eLO — Web Terminal + noVNC Desktop (ttyd)

Browser-accessible Linux shell and desktop, deployable as a single Docker web service on Render.com.

```
Browser
├── /          -> xterm.js --WebSocket /ws          -> server/pty-server.ts -> node-pty -> /bin/bash
├── /ttyd/     -> ttyd     --WebSocket /ttyd/ws      -> server/ttyd-proxy.ts -> ttyd (libwebsockets)
└── /novnc.html-> noVNC    --WebSocket /websockify   -> server/novnc-proxy.ts -> TCP 5900 (x11vnc/Xvfb)
```

`ttyd` (https://github.com/tsl0922/ttyd) is installed from the official release binary in `terminal/Dockerfile` (`TTYD_VERSION` build arg, default `1.7.7`), started by `terminal/start.sh` on `127.0.0.1:7681` with `--base-path /ttyd`, and reverse-proxied through the single public port by `server/ttyd-proxy.ts` (preserving the `tty` WebSocket subprotocol).

All served from one Render port (`PORT`), so no extra WebSocket ports are needed.

- `server/pty-server.ts`: HTTP + WebSocket (`/ws`) server, spawns `/bin/bash` via `node-pty`.
- `server/novnc-proxy.ts`: WebSocket (`/websockify`, subprotocol `binary`) ↔ TCP 5900 tunnel plus `/novnc` static assets and `/desktop`.
- `server/ttyd-proxy.ts`: reverse proxy for ttyd at `/ttyd/` (preserves `--base-path /ttyd` and WebSocket subprotocol `tty`).
- `server/api-exec.ts`: authenticated `POST /api/exec` bridge used by Pantheon WPTerm.
- `public/index.html` + `public/client.js`: xterm.js terminal UI with links to `/ttyd/` and `/novnc.html`.
- `public/novnc.html`: standard noVNC UI (`/novnc/vnc.html?autoconnect=1&resize=scale&path=websockify`); `public/novnc-lite.html`: minimal direct `RFB` fallback.
- `terminal/start.sh`: picks a free X display, starts Xvfb + fluxbox + x11vnc on TCP 5900 **and waits until VNC is accepting connections**, starts ttyd and waits for it, then `exec node dist/pty-server.js`.

## Local (Node.js)

```bash
npm install
npm run build
npm start                 # http://localhost:3000  (terminal) and /novnc.html (desktop)
```

For desktop locally, start Xvfb + x11vnc on `:0` / TCP 5900 first, or set `ENABLE_NOVNC=0` for terminal-only mode.

## Documentation

- [Installation manual](docs/INSTALLATION_MANUAL.md) — install locally (Docker/source), systemd, Render deploy, config, verification.
- [Build & run local guide](docs/BUILD_RUN_LOCAL.md) — build/run locally (Node.js or Docker), verify, troubleshoot.
- [Skills index](skills/README.md) — task-focused operator/agent skills.

## Docker / Render.com

Build (context = repo root):

```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
```

Open `http://localhost:3000/` (xterm.js), `http://localhost:3000/ttyd/` (ttyd), and `http://localhost:3000/novnc.html` (noVNC desktop). `GET /healthz` reports which backends are enabled.

### Render Blueprint (recommended)

`render.yaml` defines the `xterm-web-terminal` Docker web service:
- Dockerfile path: `./terminal/Dockerfile`
- Docker build context: `.` (repo root)
- Health check: `/healthz`
- Port: Render injects `PORT` automatically

Create a new **Blueprint** instance on Render pointing at this GitHub repo.

The root `./Dockerfile` is kept in sync with `./terminal/Dockerfile`, so a Render
web service created directly from the root `Dockerfile` (instead of the Blueprint)
also serves `/novnc.html`, `/websockify`, `/ttyd/`, and `/healthz`.

If noVNC shows a disconnected/blank desktop after a deploy:
1. Open `/healthz` and wait until `"vncReady": true` (Render free instances cold-start slowly).
2. Click **Reload** on `/novnc.html` (noVNC also auto-reconnects every 2s).
3. If `/novnc.html` returns 404, the Render service is still running the old ttyd-only
   root image — trigger a **Manual Deploy** (clear build cache) so the updated image is built.

### Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `PORT` | `3000` | HTTP/WebSocket listen port (Render sets this) |
| `ENABLE_NOVNC` | `1` | Set `0` to disable Xvfb/x11vnc & noVNC |
| `ENABLE_TTYD` | `1` | Set `0` to disable the `/ttyd/` terminal |
| `TTYD_HOST` | `127.0.0.1` | ttyd backend host for `/ttyd/` |
| `TTYD_PORT` | `7681` | ttyd backend TCP port |
| `TTYD_BASE_PATH` | `/ttyd` | ttyd `--base-path` (must match the proxy prefix) |
| `TTYD_CREDENTIALS` | unset | Optional `user:pass` basic auth for ttyd |
| `TTYD_SHELL` | `/bin/bash -l` | Command started by ttyd |
| `TTYD_MAX_CLIENTS` | `5` | ttyd `-m` max simultaneous clients (`0` = unlimited) |
| `TTYD_PING_INTERVAL` | `5` | ttyd `-P` WebSocket ping interval (seconds) |
| `TTYD_CHECK_ORIGIN` | `0` | Set `1` to enable ttyd `-O` origin checking |
| `TTYD_READONLY` | `0` | Set `1` to disable ttyd `-W` (read-only terminal) |
| `SCREEN_RESOLUTION` | `1280x800` | Xvfb/noVNC desktop resolution |
| `SCREEN_DEPTH` | `24` | Xvfb color depth |
| `VNC_HOST` | `127.0.0.1` | VNC backend host for `/websockify` |
| `VNC_PORT` | `5900` | VNC backend TCP port for `/websockify` |
| `VNC_PASS` | unset | Optional VNC password (x11vnc `-rfbauth`); when unset uses `-nopw` (VNC is localhost-only behind the proxy) |
| `NOVNC_DIR` | `/usr/share/novnc` | noVNC static assets directory |

### Pantheon WordPress + WPTerm bridge

Pantheon (PHP-only) cannot run Docker, Node daemons, WebSockets, or Xvfb/noVNC. To get terminal access from a Pantheon WordPress site, deploy `render.yaml` on Render and install the `wordpress/wp-content/plugins/elo-wpterm-bridge` plugin plus official WPTerm on Pantheon. It forwards WPTerm commands over authenticated HTTPS (`POST /api/exec`, Bearer `ELO_RENDER_TOKEN`) to `server/api-exec.ts` → `node-pty` → `/bin/bash` on Render. See [wordpress/README.md](wordpress/README.md) for the full setup.

### Notes

- Legacy JS implementation is kept under `terminal/` (`server.js`, `package.json`, `public/`) for reference; the deployed image uses the TypeScript `server/*.ts` build.
