# Skill: DALSD-style noVNC integration (Docker + Render)

## When to use
- You need to run eLO as a browser desktop (noVNC) + terminal on Render.com or Docker.
- You want the leonguyen/DALSD noVNC environment pattern (Xvfb + VNC + noVNC/websockify over one HTTP port).

## What eLO integrates
From the DALSD noVNC pattern (https://github.com/leonguyen/DALSD):
- X11 virtual display (Xvfb) + lightweight window manager (fluxbox) + xterm
- x11vnc server bound to localhost (`VNC_HOST=127.0.0.1`, `VNC_PORT=5900`)
- noVNC static UI served by the app (`/novnc.html`, `/novnc/vnc.html`)
- WebSocket bridge `/websockify` -> TCP VNC (no extra public port needed)
- Render single-port web service (`PORT` injected by Render)
- Optional VNC password (`VNC_PASS`) using x11vnc `-rfbauth` (defaults to `-nopw` because VNC is localhost-only behind the proxy)

eLO-specific additions:
- `/` xterm.js + node-pty WebSocket terminal
- `/ttyd/` ttyd terminal proxy
- `/healthz` readiness endpoint (reports `vncReady`, `ttydReady`)
- `/api/exec` authenticated exec bridge for Pantheon WPTerm

## Docker (local)
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
# open http://localhost:3000/novnc.html
# health: http://localhost:3000/healthz
```

## Render
Use `render.yaml` (Blueprint) or the root `Dockerfile`.
Key env vars:
- `PORT` (Render sets automatically)
- `ENABLE_NOVNC=1`
- `SCREEN_RESOLUTION=1280x800`
- `SCREEN_DEPTH=24`
- `VNC_GEOMETRY=1280x800`
- `VNC_HOST=127.0.0.1`
- `VNC_PORT=5900`
- `NOVNC_DIR=/usr/share/novnc`
- `VNC_PASS` (optional; keep unset for localhost-only no-password VNC)

## Troubleshooting
- `GET /healthz` first; wait for `"vncReady": true` on cold start.
- Blank/disconnected noVNC: reload `/novnc.html`; confirm `/websockify` upgrades and x11vnc is listening on 5900.
- 404 on `/novnc.html` after deploy: Render is on an old image; trigger Manual Deploy (clear build cache).
- If no desktop session: check `/tmp/xvfb.log`, `/tmp/x11vnc.log`, `/tmp/fluxbox.log` in container.
