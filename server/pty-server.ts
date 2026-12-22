/**
 * server/pty-server.ts
 *
 * Main HTTP + WebSocket server for the browser terminal and noVNC desktop:
 *   Browser index.html   -> xterm.js --WebSocket /ws         -> node-pty -> /bin/bash
 *   Browser novnc.html   -> noVNC    --WebSocket /websockify -> TCP 5900 (x11vnc)
 */
import http from 'http';
import path from 'path';
import express from 'express';
import * as pty from 'node-pty';
import WebSocket from 'ws';
import { attachNovncProxy } from './novnc-proxy';
import { attachApiExec } from './api-exec';

export interface PtyServerOptions {
  shell?: string;
  publicDir?: string;
}

export interface PtyServerHandle {
  app: express.Express;
  server: http.Server;
  ptyWss: WebSocket.Server;
  novnc: ReturnType<typeof attachNovncProxy>;
}

export function attachPtyServer(
  server: http.Server,
  options: PtyServerOptions = {},
): WebSocket.Server {
  const shell =
    options.shell ||
    process.env.SHELL ||
    (process.platform === 'win32' ? 'powershell.exe' : '/bin/bash');

  const wss = new WebSocket.Server({ noServer: true });

  wss.on('connection', (ws, req) => {
    const remote = req.socket.remoteAddress || 'unknown';
    console.log(`[pty-server] ws connected ${remote}, spawning ${shell}`);

    const ptyProcess = pty.spawn(shell, [], {
      name: 'xterm-color',
      cols: 80,
      rows: 24,
      cwd: process.env.HOME || process.cwd(),
      env: {
        ...(process.env as Record<string, string>),
        TERM: 'xterm-256color',
        COLORTERM: 'truecolor',
        DISPLAY: process.env.DISPLAY || ':0',
      } as Record<string, string>,
    });

    // PTY -> WebSocket
    ptyProcess.onData((data: string) => {
      if (ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: 'output', data }));
      }
    });

    ptyProcess.onExit(({ exitCode, signal }) => {
      console.log(`[pty-server] pty exited code=${exitCode} signal=${signal}`);
      if (ws.readyState === WebSocket.OPEN) {
        ws.send(JSON.stringify({ type: 'exit', exitCode, signal }));
        ws.close();
      }
    });

    // WebSocket -> PTY
    ws.on('message', (raw) => {
      let msg: any;
      try {
        msg = JSON.parse(raw.toString());
      } catch {
        ptyProcess.write(raw.toString());
        return;
      }
      switch (msg?.type) {
        case 'input':
          if (typeof msg.data === 'string') ptyProcess.write(msg.data);
          break;
        case 'resize': {
          const cols = Number(msg.cols);
          const rows = Number(msg.rows);
          if (Number.isFinite(cols) && Number.isFinite(rows) && cols > 0 && rows > 0) {
            try {
              ptyProcess.resize(Math.floor(cols), Math.floor(rows));
            } catch (err: any) {
              console.warn('[pty-server] resize failed:', err?.message || err);
            }
          }
          break;
        }
        case 'ping':
          if (ws.readyState === WebSocket.OPEN) {
            ws.send(JSON.stringify({ type: 'pong' }));
          }
          break;
        default:
          break;
      }
    });

    const kill = () => {
      try {
        ptyProcess.kill();
      } catch {
        // already exited
      }
    };
    ws.on('close', kill);
    ws.on('error', kill);
  });

  server.on('upgrade', (req, socket, head) => {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    if (url.pathname === '/ws' || url.pathname === '/pty') {
      wss.handleUpgrade(req, socket, head, (ws) => {
        wss.emit('connection', ws, req);
      });
      return;
    }
    // /websockify is handled by novnc-proxy.ts
  });

  return wss;
}

export function createApp(options: PtyServerOptions = {}): PtyServerHandle {
  const app = express();
  const server = http.createServer(app);
  const publicDir = options.publicDir || path.resolve(__dirname, '..', 'public');

  app.use(express.static(publicDir));

  app.get('/healthz', (_req, res) => {
    const novncEnabled = process.env.ENABLE_NOVNC !== '0';
    res.status(200).json({
      ok: true,
      shell: path.basename(options.shell || process.env.SHELL || '/bin/bash'),
      ws: '/ws',
      novnc: novncEnabled,
      websockify: novncEnabled ? '/websockify' : null,
      vnc: `${process.env.VNC_HOST || '127.0.0.1'}:${process.env.VNC_PORT || 5900}`,
      apiExec: Boolean(process.env.ELO_RENDER_TOKEN) ? '/api/exec' : null,
    });
  });

  attachApiExec(app);
  const novnc = attachNovncProxy(app, server);
  const ptyWss = attachPtyServer(server, options);

  return { app, server, ptyWss, novnc };
}

if (require.main === module) {
  const port = Number(process.env.PORT || 3000);
  const host = process.env.HOST || '0.0.0.0';
  const { server } = createApp();

  server.listen(port, host, () => {
    console.log(`[pty-server] listening on http://${host}:${port}`);
    console.log('[pty-server] terminal UI:  /          (xterm.js -> /ws)');
    console.log('[pty-server] desktop UI:   /novnc.html (noVNC -> /websockify -> TCP 5900)');
  });

  const shutdown = () => {
    console.log('[pty-server] shutting down...');
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 3000).unref();
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}
