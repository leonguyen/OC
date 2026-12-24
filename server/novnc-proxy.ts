/**
 * server/novnc-proxy.ts
 *
 * Bridges noVNC's WebSocket (/websockify) directly to the VNC server TCP port
 * (default 127.0.0.1:5900), like websockify. Also serves noVNC static assets
 * and /desktop.
 *
 * Browser: novnc.html -> noVNC --WebSocket--> /websockify
 * Backend: /websockify --TCP 5900--> x11vnc (Xvfb desktop)
 */
import fs from 'fs';
import http from 'http';
import net from 'net';
import express, { Express } from 'express';
import WebSocket from 'ws';

export interface NovncProxyOptions {
  vncHost?: string;
  vncPort?: number;
  novncDir?: string;
  enableNovnc?: boolean;
}

export interface NovncProxyHandle {
  wss: WebSocket.Server;
  vncHost: string;
  vncPort: number;
  enabled: boolean;
  handleUpgrade: (req: http.IncomingMessage, socket: any, head: Buffer) => boolean;
}

export function attachNovncProxy(
  app: Express,
  server: http.Server,
  options: NovncProxyOptions = {},
): NovncProxyHandle {
  const vncHost = options.vncHost || process.env.VNC_HOST || '127.0.0.1';
  const vncPort = Number(options.vncPort || process.env.VNC_PORT || 5900);
  const novncDir = options.novncDir || process.env.NOVNC_DIR || '/usr/share/novnc';
  const enabled = options.enableNovnc ?? process.env.ENABLE_NOVNC !== '0';

  if (enabled && fs.existsSync(novncDir)) {
    app.use('/novnc', express.static(novncDir, { fallthrough: true }));
    console.log(`[novnc] static assets: ${novncDir}`);
  } else if (enabled) {
    console.warn(`[novnc] static dir not found: ${novncDir}`);
  }

  app.get('/desktop', (_req, res) => {
    if (!enabled) {
      res.status(503).send('noVNC disabled (ENABLE_NOVNC=0)');
      return;
    }
    res.redirect('/novnc.html');
  });

  const wss = new WebSocket.Server({ noServer: true });

  wss.on('connection', (ws, req) => {
    const remote = req.socket.remoteAddress || 'unknown';
    console.log(`[novnc-proxy] ws connected ${remote} -> ${vncHost}:${vncPort}`);

    const upstream = net.connect(vncPort, vncHost);
    upstream.setNoDelay(true);
    upstream.setKeepAlive(true, 15000);
    upstream.setTimeout(0);
    (ws as any)._socket?.setTimeout?.(0);
    (ws as any)._socket?.setKeepAlive?.(true, 15000);

    // Keep the WebSocket alive through proxies/load balancers (no idle timeout).
    let alive = true;
    (ws as any).on('pong', () => { alive = true; });
    const heartbeat = setInterval(() => {
      if (ws.readyState !== WebSocket.OPEN) return;
      if (!alive) {
        try { ws.terminate(); } catch {}
        return;
      }
      alive = false;
      try { ws.ping(); } catch {}
    }, 20000);

    // WebSocket (binary frames) -> TCP RFB stream
    ws.on('message', (data) => {
      alive = true;
      if (upstream.writable) {
        upstream.write(Buffer.isBuffer(data) ? data : Buffer.from(data as any));
      }
    });

    // TCP RFB stream -> WebSocket (binary frames)
    upstream.on('data', (chunk) => {
      if (ws.readyState === WebSocket.OPEN) {
        ws.send(chunk, { binary: true });
      }
    });

    upstream.on('connect', () => {
      if (ws.readyState !== WebSocket.OPEN) upstream.destroy();
    });

    upstream.on('error', (err) => {
      console.error(`[novnc-proxy] TCP ${vncHost}:${vncPort} error: ${err.message}`);
      try {
        ws.close(1011, 'VNC backend unavailable');
      } catch {
        // ignore
      }
    });

    upstream.on('close', () => {
      try {
        ws.close();
      } catch {
        // ignore
      }
    });

    const cleanup = () => {
      clearInterval(heartbeat);
      if (!upstream.destroyed) upstream.destroy();
    };
    ws.on('close', cleanup);
    ws.on('error', cleanup);
  });

  const handleUpgrade = (req: http.IncomingMessage, socket: any, head: Buffer): boolean => {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    const p = url.pathname;
    // Accept /websockify and /novnc/websockify (noVNC path=websockify can resolve either way
    // depending on base URL). Also accept the legacy /vnc path.
    const isWebsockify =
      p === '/websockify' || p.startsWith('/websockify/') ||
      p === '/novnc/websockify' || p.startsWith('/novnc/websockify/') ||
      p === '/vnc' || p.startsWith('/vnc/');
    if (enabled && isWebsockify) {
      wss.handleUpgrade(req, socket, head, (ws) => {
        wss.emit('connection', ws, req);
      });
      return true;
    }
    return false;
  };

  return { wss, vncHost, vncPort, enabled, handleUpgrade };
}

// Standalone mode: node dist/novnc-proxy.js
if (require.main === module) {
  const app = express();
  const server = http.createServer(app);
  app.get('/healthz', (_req, res) => {
    res.status(200).json({ ok: true, proxy: 'websockify', vnc: `${process.env.VNC_HOST || '127.0.0.1'}:${process.env.VNC_PORT || 5900}` });
  });
  const novnc = attachNovncProxy(app, server);
  server.on('upgrade', (req, socket, head) => {
    if (novnc.handleUpgrade(req, socket, head)) return;
    socket.destroy();
  });
  const port = Number(process.env.PORT || 6080);
  server.listen(port, '0.0.0.0', () => {
    console.log(`[novnc-proxy] listening on http://0.0.0.0:${port} (/websockify)`);
  });
}
