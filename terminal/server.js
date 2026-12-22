const path = require('path');
const http = require('http');
const express = require('express');
const WebSocket = require('ws');
const pty = require('node-pty');

const PORT = process.env.PORT || 3000;
const SHELL = process.env.SHELL || (process.platform === 'win32' ? 'powershell.exe' : 'bash');

const app = express();
app.use(express.static(path.join(__dirname, 'public')));

app.get('/healthz', (_req, res) => {
  res.status(200).json({ ok: true });
});

const server = http.createServer(app);
const wss = new WebSocket.Server({ server, path: '/ws' });

wss.on('connection', (ws, req) => {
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
});

server.listen(PORT, () => {
  console.log(`Terminal server listening on http://0.0.0.0:${PORT}`);
});
