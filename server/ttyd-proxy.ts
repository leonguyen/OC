/**
 * server/ttyd-proxy.ts
 *
 * Reverse-proxies ttyd (http://127.0.0.1:7681, --base-path /ttyd) through the
 * single public Render port at /ttyd/. Preserves the full path (/ttyd/,
 * /ttyd/token, /ttyd/ws) and WebSocket subprotocol ("tty") required by ttyd.
 */
import http from 'http';
import httpProxy from 'http-proxy';
import express, { Express } from 'express';

export interface TtydProxyOptions {
  target?: string;
  enabled?: boolean;
}

export interface TtydProxyHandle {
  enabled: boolean;
  target: string;
  proxy: httpProxy | null;
}

export function attachTtydProxy(
  app: Express,
  server: http.Server,
  options: TtydProxyOptions = {},
): TtydProxyHandle {
  const target =
    options.target ||
    process.env.TTYD_TARGET ||
    `http://${process.env.TTYD_HOST || '127.0.0.1'}:${process.env.TTYD_PORT || 7681}`;
  const enabled = options.enabled ?? process.env.ENABLE_TTYD !== '0';

  if (!enabled) {
    return { enabled: false, target, proxy: null };
  }

  const proxy = httpProxy.createProxyServer({
    target,
    ws: true,
    changeOrigin: true,
    xfwd: true,
  });

  proxy.on('error', (err, req, res) => {
    console.error(`[ttyd-proxy] error: ${err.message}`);
    if (res && typeof (res as any).writeHead === 'function' && !(res as any).headersSent) {
      (res as any).writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
    }
    if (res && typeof (res as any).writableEnded === 'boolean' && !(res as any).writableEnded) {
      (res as any).end('ttyd backend unavailable. Ensure ttyd is running on ' + target + '\n');
    } else if (req && (req as any).socket && !(req as any).socket.destroyed) {
      try { (req as any).socket.destroy(); } catch { /* ignore */ }
    }
  });

  // Do NOT mount with app.use('/ttyd', ...) because Express strips the prefix
  // from req.url, which would break ttyd's --base-path /ttyd routing.
  app.use((req, res, next) => {
    if (req.url === '/ttyd' || req.url.startsWith('/ttyd/')) {
      proxy.web(req, res, { target });
      return;
    }
    next();
  });

  server.on('upgrade', (req, socket, head) => {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    if (url.pathname === '/ttyd/ws' || url.pathname.startsWith('/ttyd/')) {
      // http-proxy forwards req.headers verbatim, including Sec-WebSocket-Protocol: tty
      proxy.ws(req, socket, head, { target });
      return;
    }
    // /ws (node-pty) and /websockify (noVNC) are handled by their own modules.
  });

  console.log(`[ttyd-proxy] /ttyd/ -> ${target}`);
  return { enabled: true, target, proxy };
}
