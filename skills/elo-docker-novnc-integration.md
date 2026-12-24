# Skill: eLO Docker + noVNC (DALSD pattern) integration checklist

Use this when changing Docker/Render noVNC behavior in this repo.

## Files to keep in sync
- `Dockerfile` (root, used by direct Render Docker service)
- `terminal/Dockerfile` (used by `render.yaml`)
- `terminal/start.sh` (starts Xvfb/fluxbox/x11vnc/ttyd/node server)
- `server/novnc-proxy.ts` + `public/novnc.html` (websockify + UI)
- `render.yaml` (Render env defaults)

## Required runtime contract
- Single public HTTP port: `$PORT`
- WebSocket routes:
  - `/ws` -> node-pty terminal
  - `/ttyd/ws` -> ttyd
  - `/websockify` (subprotocol `binary`) -> VNC TCP 5900
- UI routes: `/`, `/ttyd/`, `/novnc.html`, `/desktop`
- Health: `/healthz` returns `novnc`, `vncReady`, `ttydReady`

## noVNC/VNC env (DALSD-style)
- `ENABLE_NOVNC=1`
- `SCREEN_RESOLUTION=1280x800`
- `SCREEN_DEPTH=24`
- `VNC_GEOMETRY=1280x800` (alias supported by start.sh)
- `VNC_HOST=127.0.0.1`
- `VNC_PORT=5900`
- `NOVNC_DIR=/usr/share/novnc`
- `VNC_PASS` optional (x11vnc `-rfbauth`; empty => `-nopw`)

## Smoke test (container)
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
curl -fsS http://localhost:3000/healthz
# then open /novnc.html and /ttyd/
```

## Notes
- Keep VNC bound to localhost; only expose via websockify proxy on `$PORT`.
- Preserve WebSocket subprotocols when editing proxies.
- If Render serves stale image, redeploy with clear build cache.
