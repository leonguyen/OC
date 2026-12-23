# Skill: eLO web terminal / noVNC ops

## When to use
- You need to build, run, or debug the eLO browser terminal (xterm.js + ttyd) / noVNC desktop service.
- You need to verify `/healthz`, `/ttyd/`, or `/novnc.html` behavior.

## Local (Node)
```bash
npm install
npm run build
PORT=3000 npm start
# http://localhost:3000/        (xterm.js)
# http://localhost:3000/ttyd/   (ttyd, if enabled)
# http://localhost:3000/novnc.html (noVNC, if enabled)
```

## Docker
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
docker run --rm -p 3000:3000 elo-terminal
```

## Health / smoke checks
```bash
curl -fsS http://localhost:3000/healthz
# expect JSON showing enabled backends
```

## Key env vars
- `PORT` (default 3000)
- `ENABLE_TTYD=0/1`, `TTYD_PORT`, `TTYD_BASE_PATH=/ttyd`
- `ENABLE_NOVNC=0/1`, `VNC_HOST`, `VNC_PORT`
- `ELO_RENDER_TOKEN` / exec bridge settings for Pantheon WPTerm (`/api/exec`)

## Debug tips
- ttyd not reachable: confirm `ENABLE_TTYD=1`, ttyd binary present, and `TTYD_BASE_PATH` matches proxy prefix.
- noVNC blank: confirm Xvfb+x11vnc started and TCP 5900 reachable inside container; check `/healthz`.
- WebSocket issues behind proxy: ensure proxy preserves subprotocols (`tty` for ttyd, `binary` for websockify) and forwards upgrade headers.
