# Pantheon WordPress + WPTerm → eLO Render Bridge

Pantheon runs PHP/WordPress only (no Docker, Node.js daemons, WebSockets, or Xvfb/VNC), so the full `node-pty` + noVNC stack stays on **Render** while your **Pantheon WordPress site** gets terminal access via the official **WPTerm** plugin.

```
Pantheon (WordPress / PHP)
  WPTerm (Tools > WPTerm)  --AJAX/PHP exec-->  elo-wpterm-bridge/bin/elo.php
                                                   |
                                     HTTPS POST /api/exec (Bearer token)
                                                   ▼
Render (terminal/Dockerfile)
  server/api-exec.ts  -> node-pty -> /bin/bash
  server/pty-server.ts  -> xterm.js (/ws)  +  noVNC (/novnc.html -> /websockify -> TCP 5900)
```

## 1. Deploy the Render backend

`render.yaml` already defines the `xterm-web-terminal` Docker service. In Render Dashboard:
1. Deploy the Blueprint from `https://github.com/leonguyen/eLO`.
2. Set `ELO_RENDER_TOKEN` to a strong secret (e.g. `openssl rand -hex 32`); `sync: false`, never commit it.
3. Note the service URL, e.g. `https://xterm-web-terminal.onrender.com`.
4. Check `/healthz` — `apiExec` should show `"/api/exec"`.

## 2. Configure the Pantheon WordPress site

Using Terminus (replace `<site>` and `<env>`):

```bash
terminus env:env-var:set <site>.dev ELO_RENDER_URL https://xterm-web-terminal.onrender.com
terminus env:env-var:set <site>.dev ELO_RENDER_TOKEN <same-secret-as-render>
```

Alternatively add the constants from `wp-config-elo-bridge.php` to `wp-config.php` (do not commit secrets).

Copy `pantheon.yml` to the root of your Pantheon site repo to protect `/wp-content/uploads/elo-bridge/*` and the bridge binaries from public web access.

## 3. Install WPTerm + the bridge plugin on Pantheon

Put the site in **SFTP mode** (or commit to the site's Pantheon Git repo), then:

```bash
# Install official WPTerm plugin (wordpress.org/plugins/wpterm)
terminus remote:wp <site>.dev -- plugin install wpterm --activate

# Upload/copy wp-content/plugins/elo-wpterm-bridge into the site's wp-content/plugins/
# Activate it:
terminus remote:wp <site>.dev -- plugin activate elo-wpterm-bridge

# Verify the bridge:
terminus remote:wp <site>.dev -- elo status
terminus remote:wp <site>.dev -- elo exec "echo ELO_BRIDGE_OK"
```

Or configure the credentials with:
```bash
terminus remote:wp <site>.dev -- elo configure --url=https://xterm-web-terminal.onrender.com --token=<secret>
```
(this writes `wp-content/uploads/elo-bridge/config.json` with mode `0600`).

> **Important:** WPTerm 1.3 requires PHP `exec`/`shell_exec`/`popen` (Pantheon allows these) and refuses access if `DISALLOW_FILE_MODS` is defined on the site. Check `terminus remote:wp <site>.dev -- config get DISALLOW_FILE_MODS`. Also enable WPTerm password protection under **Tools → WPTerm**.

## 4. Use in WPTerm

Open **WordPress Admin → Tools → WPTerm** and run:

```bash
php /code/wp-content/plugins/elo-wpterm-bridge/bin/elo.php "whoami && pwd"
# or the bash helper:
/code/wp-content/plugins/elo-wpterm-bridge/bin/elo "uname -a"
```

Commands with colors/ANSI work (WPTerm's xterm.js UI renders output from the Render PTY). Output is capped at 1 MiB and each command times out after 60s by default (`ELO_EXEC_TIMEOUT_MS` on Render).

The full browser terminals and noVNC desktop remain on Render:
- `https://xterm-web-terminal.onrender.com/` — xterm.js + node-pty WebSocket (`/ws`)
- `https://xterm-web-terminal.onrender.com/ttyd/` — ttyd WebSocket (`/ttyd/ws`)
- `https://xterm-web-terminal.onrender.com/novnc.html` — noVNC → `/websockify` → TCP 5900

The Pantheon admin page (**Tools → eLO Bridge**) shows connection status, WPTerm usage, and a "Test Render exec" button.

## Security notes

- `ELO_RENDER_TOKEN` grants shell execution on the Render container. Keep it secret, rotate it if exposed, and never commit it.
- WPTerm is admin-only; enable its built-in password protection and restrict admin access on Pantheon.
- `protected_web_paths` in `pantheon.yml` blocks direct web requests to the config file and helper scripts.
