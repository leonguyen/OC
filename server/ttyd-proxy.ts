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
  handleUpgrade: (req: http.IncomingMessage, socket: any, head: Buffer) => boolean;
}

export function attachTtydProxy(
  app: Express,
  _server: http.Server,
  options: TtydProxyOptions = {},
): TtydProxyHandle {
  const target =
    options.target ||
    process.env.TTYD_TARGET ||
    `http://${process.env.TTYD_HOST || '127.0.0.1'}:${process.env.TTYD_PORT || 7681}`;
  const enabled = options.enabled ?? process.env.ENABLE_TTYD !== '0';

  if (!enabled) {
    return { enabled: false, target, proxy: null, handleUpgrade: () => false };
  }

  const proxy = httpProxy.createProxyServer({
    target,
    ws: true,
    changeOrigin: true,
    xfwd: true,
    // Preserve /ttyd/* path (ttyd is started with --base-path /ttyd).
    ignorePath: false,
    autoRewrite: false,
  });

  proxy.on('error', (err, req, res) => {
    console.error(`[ttyd-proxy] error: ${err.message}`);
    if (res && typeof (res as any).writeHead === 'function' && !(res as any).headersSent) {
      try { (res as any).writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' }); } catch {}
    }
    if (res && typeof (res as any).end === 'function' && !(res as any).writableEnded) {
      try { (res as any).end('ttyd backend unavailable. Ensure ttyd is running on ' + target + '\n'); } catch {}
      return;
    }
    const sock = (req as any)?.socket;
    if (sock && !sock.destroyed) {
      try { sock.destroy(); } catch { /* ignore */ }
    }
  });

  // Do NOT mount with app.use('/ttyd', ...) because Express strips the prefix
  // from req.url, which would break ttyd's --base-path /ttyd routing.
  app.use((req, res, next) => {
    if (req.url === '/ttyd') {
      res.redirect(302, '/ttyd/');
      return;
    }
    if (req.url === '/ttyd/' || req.url.startsWith('/ttyd/')) {
      proxy.web(req, res, { target }, (err) => {
        console.error(`[ttyd-proxy] web error: ${err.message}`);
        if (!res.headersSent) res.status(502).type('text/plain').send('ttyd backend unavailable: ' + err.message);
      });
      return;
    }
    next();
  });

  const handleUpgrade = (req: http.IncomingMessage, socket: any, head: Buffer): boolean => {
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    if (url.pathname === '/ttyd/ws' || url.pathname === '/ttyd/' || url.pathname.startsWith('/ttyd/')) {
      proxy.ws(req, socket, head, { target });
      return true;
    }
    return false;
  };

  console.log(`[ttyd-proxy] /ttyd/ -> ${target}`);
  return { enabled: true, target, proxy, handleUpgrade };
}
