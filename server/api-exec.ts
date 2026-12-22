/**
 * server/api-exec.ts
 *
 * Authenticated HTTP exec bridge used by the WordPress/WPTerm plugin on Pantheon.
 * Pantheon (PHP-only) -> POST /api/exec (Bearer token) -> node-pty -> /bin/bash
 *
 * Configure ELO_RENDER_TOKEN on the Render service (sync: false in render.yaml).
 * When the token is unset this endpoint stays disabled (503).
 */
import crypto from 'crypto';
import express, { Request, Response } from 'express';
import * as pty from 'node-pty';

const MAX_OUTPUT_BYTES = 1024 * 1024; // 1 MiB
const DEFAULT_TIMEOUT_MS = Number(process.env.ELO_EXEC_TIMEOUT_MS || 60000);

function tokenMatches(req: Request, expected: string): boolean {
  const auth = req.header('authorization') || '';
  const bearer = auth.toLowerCase().startsWith('bearer ') ? auth.slice(7).trim() : '';
  const provided = bearer || req.header('x-elo-token') || '';
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

function extractCommand(req: Request): string | null {
  if (typeof req.body === 'string') return req.body.trim();
  if (req.body && typeof req.body.command === 'string') return req.body.command.trim();
  return null;
}

export function attachApiExec(app: express.Express): void {
  app.post(
    '/api/exec',
    express.text({ type: 'text/plain', limit: '64kb' }),
    express.json({ limit: '64kb' }),
    (req: Request, res: Response) => {
      const expected = process.env.ELO_RENDER_TOKEN;
      if (!expected) {
        res.status(503).json({ ok: false, error: 'ELO_RENDER_TOKEN not configured on Render' });
        return;
      }
      if (!tokenMatches(req, expected)) {
        res.status(401).json({ ok: false, error: 'Unauthorized' });
        return;
      }

      const command = extractCommand(req);
      if (!command) {
        res.status(400).json({ ok: false, error: 'Missing command (text/plain body or JSON {"command": "..."})' });
        return;
      }

      const shell = process.env.ELO_EXEC_SHELL || process.env.SHELL || '/bin/bash';
      let output = '';
      let finished = false;

      const child = pty.spawn(shell, ['-lc', command], {
        name: 'xterm-256color',
        cols: 120,
        rows: 40,
        cwd: process.env.HOME || process.cwd(),
        env: {
          ...(process.env as Record<string, string>),
          TERM: 'xterm-256color',
          COLORTERM: 'truecolor',
          DISPLAY: process.env.DISPLAY || ':0',
        } as Record<string, string>,
      });

      const finish = (exitCode: number, timedOut = false) => {
        if (finished) return;
        finished = true;
        clearTimeout(timer);
        res.setHeader('X-ELO-Exit-Code', String(exitCode));
        if (timedOut) res.setHeader('X-ELO-Timed-Out', '1');
        if (req.header('accept') === 'application/json') {
          res.json({ ok: exitCode === 0 && !timedOut, exitCode, timedOut, output });
        } else {
          res.type('text/plain; charset=utf-8').send(output);
        }
      };

      const timer = setTimeout(() => {
        try { child.kill(); } catch { /* ignore */ }
        finish(124, true);
      }, DEFAULT_TIMEOUT_MS);

      child.onData((data: string) => {
        if (output.length < MAX_OUTPUT_BYTES) {
          output += data.slice(0, MAX_OUTPUT_BYTES - output.length);
        }
      });

      child.onExit(({ exitCode }) => {
        finish(typeof exitCode === 'number' ? exitCode : 1);
      });
    },
  );
}
