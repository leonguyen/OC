# eLO Installation Manual

This manual covers installing **eLO** (web terminal + ttyd + noVNC desktop) on a local machine or server, running it as a service, and deploying with Docker/Render.

> For a quick dev run, see [`BUILD_RUN_LOCAL.md`](./BUILD_RUN_LOCAL.md).

## 1) System requirements

### Supported platforms
- **Linux (recommended)**: full feature set (xterm.js + ttyd + Xvfb/x11vnc/noVNC desktop).
- **macOS**: Node/xterm.js terminal works for dev; full noVNC desktop stack is best via Docker.
- **Windows**: use WSL2 or Docker for the full stack.

### Minimum resources
- CPU: 1 vCPU (2+ recommended)
- RAM: 512 MB minimum (1 GB+ recommended with noVNC desktop)
- Disk: 1 GB free (more for Docker image/build cache)

### Network/ports
- One public HTTP port (default `3000`, or Render-provided `PORT`).
- Internal localhost-only backends (inside container/host):
  - ttyd: `127.0.0.1:7681` (default)
  - VNC: `127.0.0.1:5900` (default)

## 2) Install methods (choose one)

| Method | Best for | Includes desktop/noVNC |
|---|---|---|
| Docker (recommended) | Production-like/local full stack | Yes |
| Node.js (source) | Development, terminal-only | Only if you install Xvfb/x11vnc/ttyd yourself |
| Render Blueprint/Docker | Hosted deployment | Yes |

---

## 3) Method A — Install & run with Docker (recommended)

### 3.1 Install Docker
Follow Docker’s official install for your OS, then verify:
```bash
docker --version
docker run --rm hello-world
```

### 3.2 Get the source
```bash
git clone https://github.com/leonguyen/eLO.git
cd eLO
```

### 3.3 Build the image
From repo root (build context must be `.`):
```bash
docker build -f terminal/Dockerfile -t elo-terminal .
```

Optional: pin ttyd version at build time:
```bash
docker build -f terminal/Dockerfile --build-arg TTYD_VERSION=1.7.7 -t elo-terminal .
```

### 3.4 Run
```bash
docker run --rm -p 3000:3000 --name elo-terminal elo-terminal
```

Open:
- `http://localhost:3000/` (xterm.js)
- `http://localhost:3000/ttyd/` (ttyd)
- `http://localhost:3000/novnc.html` (desktop)
- `http://localhost:3000/healthz` (health)

### 3.5 Run with persistent data (recommended)
```bash
mkdir -p ./data
docker run -d --restart unless-stopped \
  -p 3000:3000 \
  -v "$(pwd)/data:/data" \
  --name elo-terminal \
  elo-terminal
```

Logs / status:
```bash
docker ps
docker logs -f elo-terminal
curl -sS http://localhost:3000/healthz
```

Stop/remove:
```bash
docker rm -f elo-terminal
```

### 3.6 Docker Compose (optional)
Create `docker-compose.yml`:
```yaml
services:
  elo:
    build:
      context: .
      dockerfile: terminal/Dockerfile
    image: elo-terminal:local
    ports:
      - "3000:3000"
    environment:
      PORT: "3000"
      ENABLE_NOVNC: "1"
      ENABLE_TTYD: "1"
      SCREEN_RESOLUTION: "1280x800"
      SCREEN_DEPTH: "24"
      # VNC_PASS: "change-me"   # optional
    volumes:
      - ./data:/data
    restart: unless-stopped
```
Run:
```bash
docker compose up -d --build
docker compose logs -f
```

---

## 4) Method B — Install from source (Node.js)

### 4.1 Install system packages

#### Debian/Ubuntu
```bash
sudo apt-get update
sudo apt-get install -y \
  ca-certificates curl git bash \
  python3 make g++ build-essential
```

Install Node.js 20+ (example using NodeSource):
```bash
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
sudo apt-get install -y nodejs
node -v && npm -v
```

#### macOS (dev / terminal)
```bash
xcode-select --install   # if needed
brew install node@20 git python
node -v && npm -v
```

### 4.2 (Optional) Install desktop/ttyd deps for native full stack (Linux)
```bash
sudo apt-get install -y \
  xvfb x11vnc fluxbox xterm novnc websockify \
  xauth x11-utils fonts-dejavu-core procps
```

Install `ttyd` (Linux amd64 example; adjust version/arch as needed):
```bash
TTYD_VERSION=1.7.7
curl -fsSL "https://github.com/tsl0922/ttyd/releases/download/${TTYD_VERSION}/ttyd.x86_64" -o /usr/local/bin/ttyd
chmod +x /usr/local/bin/ttyd
ttyd --version
```

> For most users, Docker is simpler than installing the full native desktop stack.

### 4.3 Get the source
```bash
git clone https://github.com/leonguyen/eLO.git
cd eLO
```

### 4.4 Install Node dependencies
```bash
npm install
```

### 4.5 Build
```bash
npm run build
```

### 4.6 Run
Terminal-only (works without Xvfb/ttyd installed):
```bash
ENABLE_NOVNC=0 ENABLE_TTYD=0 PORT=3000 npm start
```

Full stack on a Linux host with deps installed (uses `terminal/start.sh`):
```bash
chmod +x terminal/start.sh
PORT=3000 ENABLE_NOVNC=1 ENABLE_TTYD=1 ./terminal/start.sh
```

### 4.7 Verify
```bash
curl -sS http://localhost:3000/healthz
```
Then open `http://localhost:3000/`.

---

## 5) Run as a systemd service (Linux, source install)

Create `/etc/systemd/system/elo-terminal.service`:
```ini
[Unit]
Description=eLO Web Terminal/noVNC
After=network.target

[Service]
Type=simple
WorkingDirectory=/opt/eLO
ExecStart=/usr/bin/env node /opt/eLO/dist/pty-server.js
# For full native stack instead use:
# ExecStart=/bin/bash /opt/eLO/terminal/start.sh
Restart=always
RestartSec=3
User=elo
Group=elo
Environment=NODE_ENV=production
Environment=PORT=3000
Environment=ENABLE_NOVNC=0
Environment=ENABLE_TTYD=0
Environment=XDG_CONFIG_HOME=/opt/eLO/data/config

[Install]
WantedBy=multi-user.target
```

Install + enable:
```bash
sudo useradd -r -m -s /usr/sbin/nologin elo || true
sudo mkdir -p /opt/eLO
sudo rsync -a --exclude node_modules . /opt/eLO/
cd /opt/eLO && sudo npm install && sudo npm run build
sudo mkdir -p /opt/eLO/data/config && sudo chown -R elo:elo /opt/eLO
sudo systemctl daemon-reload
sudo systemctl enable --now elo-terminal
sudo systemctl status elo-terminal --no-pager
```

Logs:
```bash
journalctl -u elo-terminal -f
```

> For the full desktop stack, prefer the Docker method (it packages Xvfb/x11vnc/fluxbox/novnc/ttyd correctly).

---

## 6) Deploy on Render.com

### Option 1: Blueprint (recommended)
- Repo includes `render.yaml` (Docker web service, `terminal/Dockerfile`, health check `/healthz`).
- In Render: **New +** -> **Blueprint** -> select this repo.

### Option 2: Docker web service
- Create a Render Web Service pointing to the repo.
- Use the root `Dockerfile` (kept in sync) or `terminal/Dockerfile`.
- Render injects `PORT` automatically.

### Post-deploy check
```bash
curl -sS https://<your-service>.onrender.com/healthz
```
Open `/novnc.html` (and click Reload once on cold start if needed).

If `/novnc.html` 404s on an existing service, redeploy with **clear build cache** (stale old image).

---

## 7) Configuration reference

| Variable | Default | Description |
|---|---:|---|
| `PORT` | `3000` | Public HTTP/WebSocket port (Render sets this) |
| `ENABLE_NOVNC` | `1` | Enable Xvfb/x11vnc/noVNC desktop |
| `ENABLE_TTYD` | `1` | Enable ttyd terminal |
| `SCREEN_RESOLUTION` | `1280x800` | Desktop resolution |
| `SCREEN_DEPTH` | `24` | X display depth |
| `VNC_HOST` | `127.0.0.1` | VNC bind/target host |
| `VNC_PORT` | `5900` | VNC TCP port |
| `VNC_PASS` | unset | Optional VNC password (x11vnc `-rfbauth`); unset = `-nopw` |
| `NOVNC_DIR` | `/usr/share/novnc` | noVNC static assets |
| `TTYD_HOST` | `127.0.0.1` | ttyd bind host |
| `TTYD_PORT` | `7681` | ttyd port |
| `TTYD_BASE_PATH` | `/ttyd` | ttyd base path |
| `TTYD_CREDENTIALS` | unset | `user:pass` basic auth |
| `TTYD_SHELL` | `/bin/bash -l` | ttyd shell command |
| `TTYD_MAX_CLIENTS` | `5` | max ttyd clients (`0` unlimited) |
| `TTYD_PING_INTERVAL` | `5` | WS ping interval seconds |
| `TTYD_CHECK_ORIGIN` | `0` | enable origin check |
| `TTYD_READONLY` | `0` | read-only ttyd |

Security notes:
- VNC listens on localhost and is exposed only through the `/websockify` proxy on the main port.
- Set `TTYD_CREDENTIALS` / `VNC_PASS` as appropriate for your threat model (and prefer platform secrets, not committed files).
- Treat `ELO_RENDER_TOKEN` / API tokens as secrets (used by `/api/exec` bridge).

## 8) Post-install verification checklist

```bash
# service up
curl -fsS http://localhost:3000/healthz
# terminal page loads
curl -I http://localhost:3000/
# ttyd route responds (when enabled)
curl -I http://localhost:3000/ttyd/
# novnc route responds (when enabled)
curl -I http://localhost:3000/novnc.html
```
In browser: confirm shell prompt at `/`, terminal at `/ttyd/`, desktop at `/novnc.html`.

## 9) Updating

### Docker
```bash
git pull
docker build -f terminal/Dockerfile -t elo-terminal .
docker rm -f elo-terminal
docker run -d --restart unless-stopped -p 3000:3000 -v "$(pwd)/data:/data" --name elo-terminal elo-terminal
```

### Source
```bash
git pull
npm install
npm run build
# restart your process/service
```

## 10) Troubleshooting (install-time)

- **`node-pty` build fails**: install python3/make/g++/build-essential (see section 4.1).
- **`EACCES` on port 80/443**: use a high port (3000) or run behind a reverse proxy.
- **Blank noVNC**: wait for `"vncReady":true` in `/healthz`, reload; check `/tmp/x11vnc.log`.
- **`ttyd` missing**: use Docker image or install ttyd binary; or set `ENABLE_TTYD=0`.
- **Render 404 for `/novnc.html`**: stale image; redeploy with clear build cache.

For runtime ops details, also see `skills/elo-terminal.md` and `skills/dalsd-novnc-render.md`.
