const path = require('path');
const http = require('http');
const fs = require('fs');
const express = require('express');
const WebSocket = require('ws');
const pty = require('node-pty');
const httpProxy = require('http-proxy');

const PORT = Number(process.env.PORT || 3000);
const SHELL = process.env.SHELL || (process.platform === 'win32' ? 'powershell.exe' : 'bash');
const ENABLE_NOVNC = process.env.ENABLE_NOVNC !== '0';
const NOVNC_DIR = process.env.NOVNC_DIR || '/usr/share/novnc';
const WEBSOCKIFY_TARGET = process.env.WEBSOCKIFY_TARGET || 'http://127.0.0.1:6080';

const app = express();
app.use(express.static(path.join(__dirname, 'public')));

app.get('/healthz', (_req, res) => {
  res.status(200).json({
    ok: true,
    novnc: ENABLE_NOVNC,
    shell: path.basename(SHELL),
    ws: '/ws',
    desktop: ENABLE_NOVNC ? '/desktop' : null,
  });
});

app.get('/desktop', (_req, res) => {
  // Convenience redirect to noVNC with websocket path preconfigured for this app.
  res.redirect('/novnc/vnc.html?autoconnect=1&resize=scale&path=websockify');
});

// Proxy helper for noVNC HTTP assets and websockify websocket path.
const vncProxy = httpProxy.createProxyServer({
  target: WEBSOCKIFY_TARGET,
  ws: true,
  changeOrigin: true,
  xfwd: true,
});

vncProxy.on('error', (err, req, res) => {
  console.error('[vnc-proxy] error:', err.message);
  if (res && typeof res.writeHead === 'function' && !res.headersSent) {
    res.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
  }
  if (res && !res.writableEnded) {
    res.end('noVNC backend unavailable. Ensure websockify/Xvfb/x11vnc are running.\n');
  } else if (req && req.socket && !req.socket.destroyed) {
    try { req.socket.destroy(); } catch {}
  }
});

// Serve noVNC static UI when available (mounted at /novnc/)
if (ENABLE_NOVNC && fs.existsSync(NOVNC_DIR)) {
  app.use('/novnc', express.static(NOVNC_DIR, { fallthrough: true }));
  console.log(`[novnc] static dir: ${NOVNC_DIR}`);
} else if (ENABLE_NOVNC) {
  console.warn(`[novnc] static dir not found: ${NOVNC_DIR} (desktop UI may be unavailable)`);
}

// Proxy /websockify (and /websockify/*) to websockify server
app.use('/websockify', (req, res) => {
  if (!ENABLE_NOVNC) return res.status(503).send('noVNC disabled');
  vncProxy.web(req, res, { target: WEBSOCKIFY_TARGET });
});

const server = http.createServer(app);
const wss = new WebSocket.Server({ noServer: true });

function attachTerminal(ws, req) {
  const remote = req.socket.remoteAddress || 'unknown';
  console.log(`[ws] connected: ${remote}`);

  const ptyProcess = pty.spawn(SHELL, [], {
    name: 'xterm-color',
    cols: 80,
    rows: 24,
    cwd: process.env.HOME || process.cwd(),
    env: {
      ...process.env,
      TERM: 'xterm-256color',
      COLORTERM: 'truecolor',
      DISPLAY: process.env.DISPLAY || ':0',
    },
  });

  // PTY -> WebSocket
  ptyProcess.onData((data) => {
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type: 'output', data }));
    }
  });

  ptyProcess.onExit(({ exitCode, signal }) => {
    console.log(`[pty] exited code=${exitCode} signal=${signal}`);
    if (ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type: 'exit', exitCode, signal }));
      ws.close();
    }
  });

  // WebSocket -> PTY
  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      // Treat plain text as input for simple clients
      ptyProcess.write(raw.toString());
      return;
    }

    switch (msg.type) {
      case 'input':
        if (typeof msg.data === 'string') ptyProcess.write(msg.data);
        break;
      case 'resize': {
        const cols = Number(msg.cols);
        const rows = Number(msg.rows);
        if (Number.isFinite(cols) && Number.isFinite(rows) && cols > 0 && rows > 0) {
          try {
            ptyProcess.resize(Math.floor(cols), Math.floor(rows));
          } catch (err) {
            console.warn('[pty] resize failed:', err.message);
          }
        }
        break;
      }
      case 'ping':
        if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify({ type: 'pong' }));
        break;
      default:
        // ignore unknown messages
        break;
    }
  });

  ws.on('close', () => {
    console.log(`[ws] disconnected: ${remote}`);
    try {
      ptyProcess.kill();
    } catch {
      // already exited
    }
  });

  ws.on('error', (err) => {
    console.error('[ws] error:', err.message);
    try {
      ptyProcess.kill();
    } catch {
      // ignore
    }
  });
}

wss.on('connection', attachTerminal);

server.on('upgrade', (req, socket, head) => {
  const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);

  // Terminal PTY websocket
  if (url.pathname === '/ws') {
    wss.handleUpgrade(req, socket, head, (ws) => {
      wss.emit('connection', ws, req);
    });
    return;
  }

  // noVNC/websockify websocket proxy
  if (ENABLE_NOVNC && (url.pathname === '/websockify' || url.pathname.startsWith('/websockify/'))) {
    vncProxy.ws(req, socket, head, { target: WEBSOCKIFY_TARGET });
    return;
  }

  socket.destroy();
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`Terminal server listening on http://0.0.0.0:${PORT}`);
  console.log(`PTY WebSocket: /ws`);
  if (ENABLE_NOVNC) {
    console.log(`noVNC UI: /desktop (proxy /websockify -> ${WEBSOCKIFY_TARGET})`);
  }
});
