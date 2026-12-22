#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-7681}"
TTYD_SHELL="${TTYD_SHELL:-/bin/bash -l}"
TTYD_MAX_CLIENTS="${TTYD_MAX_CLIENTS:-0}"
TTYD_PING_INTERVAL="${TTYD_PING_INTERVAL:-5}"

ARGS=(-p "$PORT" -W -P "$TTYD_PING_INTERVAL")
if [ "$TTYD_MAX_CLIENTS" != "0" ]; then
  ARGS+=(-m "$TTYD_MAX_CLIENTS")
fi
if [ "${TTYD_CHECK_ORIGIN:-0}" = "1" ]; then
  ARGS+=(-O)
fi
if [ -n "${TTYD_CREDENTIALS:-}" ]; then
  ARGS+=(-c "$TTYD_CREDENTIALS")
fi

echo "[ttyd] listening on :${PORT}"
exec ttyd "${ARGS[@]}" ${TTYD_SHELL}
