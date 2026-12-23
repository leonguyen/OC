#!/usr/bin/env bash
set -euo pipefail

export SCREEN_RESOLUTION="${SCREEN_RESOLUTION:-1280x800}"
export SCREEN_DEPTH="${SCREEN_DEPTH:-24}"
export ENABLE_NOVNC="${ENABLE_NOVNC:-1}"
export ENABLE_TTYD="${ENABLE_TTYD:-1}"
export NOVNC_DIR="${NOVNC_DIR:-/usr/share/novnc}"
export VNC_HOST="${VNC_HOST:-127.0.0.1}"
export VNC_PORT="${VNC_PORT:-5900}"
export VNC_PASS="${VNC_PASS:-}"
export VNC_GEOMETRY="${VNC_GEOMETRY:-${SCREEN_RESOLUTION}}"
export TTYD_HOST="${TTYD_HOST:-127.0.0.1}"
export TTYD_PORT="${TTYD_PORT:-7681}"
export TTYD_BASE_PATH="${TTYD_BASE_PATH:-/ttyd}"
export TTYD_SHELL="${TTYD_SHELL:-/bin/bash -l}"
export TTYD_MAX_CLIENTS="${TTYD_MAX_CLIENTS:-5}"
export TTYD_PING_INTERVAL="${TTYD_PING_INTERVAL:-5}"
export TTYD_CHECK_ORIGIN="${TTYD_CHECK_ORIGIN:-0}"
export TTYD_READONLY="${TTYD_READONLY:-0}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/data/config}"
export PORT="${PORT:-3000}"

# Render may inject PORT=7681 (ttyd default). Keep the internal ttyd port distinct
# from the public HTTP port so the Node server can bind $PORT without conflict.
if [ "$TTYD_PORT" = "$PORT" ]; then
  TTYD_PORT=$((PORT + 1))
  echo "[start] TTYD_PORT collided with PORT=${PORT}; using internal ttyd port ${TTYD_PORT}"
fi

mkdir -p "${HOME:-/tmp}/.vnc" /tmp/.X11-unix "${XDG_CONFIG_HOME}" 2>/dev/null || true

# Optional VNC password (integrated from leonguyen/DALSD noVNC pattern).
# x11vnc reads an rfbauth file; when VNC_PASS is empty we run with -nopw (local-only bind).
VNC_AUTH_ARGS=(-nopw)
if [ -n "$VNC_PASS" ]; then
  if command -v x11vnc >/dev/null 2>&1; then
    x11vnc -storepasswd "$VNC_PASS" "${HOME:-/tmp}/.vnc/passwd" >/tmp/x11vnc-pass.log 2>&1 || true
    if [ -s "${HOME:-/tmp}/.vnc/passwd" ]; then
      VNC_AUTH_ARGS=(-rfbauth "${HOME:-/tmp}/.vnc/passwd")
      echo "[start] VNC password configured"
    else
      echo "[start] WARNING: failed to store VNC password; falling back to -nopw" >&2
    fi
  fi
fi

# Pick a free X display so a stale :0 lock never breaks Xvfb/x11vnc.
CHOSEN_DISPLAY=""
for n in 0 1 2 3 4 5 6 7 8 9; do
  if [ ! -e "/tmp/.X11-unix/X${n}" ] && [ ! -e "/tmp/.X${n}-lock" ]; then
    CHOSEN_DISPLAY=":${n}"
    break
  fi
done
export DISPLAY="${CHOSEN_DISPLAY:-${DISPLAY:-:0}}"


cleanup() {
  local pids=("${TTYD_PID:-}" "${XTERM_PID:-}" "${X11VNC_PID:-}" "${FLUXBOX_PID:-}" "${XVFB_PID:-}")
  for pid in "${pids[@]}"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
}
trap cleanup EXIT INT TERM

if [ "$ENABLE_NOVNC" != "0" ]; then
  echo "[start] launching Xvfb on ${DISPLAY} (${SCREEN_RESOLUTION}x${SCREEN_DEPTH})"
  Xvfb "$DISPLAY" -screen 0 "${SCREEN_RESOLUTION}x${SCREEN_DEPTH}" -nolisten tcp -ac >/tmp/xvfb.log 2>&1 &
  XVFB_PID=$!

  for i in $(seq 1 40); do
    if [ -S "/tmp/.X11-unix/X${DISPLAY#:}" ] || xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then
      break
    fi
    sleep 0.2
  done

  echo "[start] launching fluxbox"
  # Minimal fluxbox session: show a terminal so the desktop is not a blank screen.
  mkdir -p "${HOME:-/tmp}/.fluxbox"
  cat > "${HOME:-/tmp}/.fluxbox/init" <<'INIT'
session.screen0.toolbar.visible: false
session.screen0.rootCommand: xsetroot -solid '#1e1e2e'
session.screen0.workspaces: 1
session.screen0.workspaceNames: Desktop
INIT
  cat > "${HOME:-/tmp}/.fluxbox/startup" <<'FB'
#!/bin/sh
xsetroot -solid '#1e1e2e' 2>/dev/null || true
exec fluxbox
FB
  chmod +x "${HOME:-/tmp}/.fluxbox/startup"
  fluxbox -rc "${HOME:-/tmp}/.fluxbox/init" >/tmp/fluxbox.log 2>&1 &
  FLUXBOX_PID=$!

  # fluxbox -rc does not execute ~/.fluxbox/startup, so launch the visible
  # desktop terminal explicitly once X11 is up.
  for i in $(seq 1 20); do
    if xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then break; fi
    sleep 0.2
  done
  xterm -display "$DISPLAY" -geometry 100x30+20+20 -fa 'Monospace' -fs 11 \
    -bg '#11111b' -fg '#cdd6f4' -title 'eLO Desktop Shell' >/tmp/xterm.log 2>&1 &
  XTERM_PID=$!

  echo "[start] launching x11vnc on ${VNC_HOST}:${VNC_PORT}"
  # -localhost keeps VNC bound to loopback (websockify proxy reaches it locally).
  # Password is opt-in via VNC_PASS (see DALSD-style VNC auth integration).
  x11vnc -display "$DISPLAY" \
    -forever -shared \
    -rfbport "$VNC_PORT" \
    -localhost \
    "${VNC_AUTH_ARGS[@]}" \
    -noxdamage \
    -nowf \
    -quiet \
    >/tmp/x11vnc.log 2>&1 &
  X11VNC_PID=$!

  VNC_READY=0
  for i in $(seq 1 40); do
    if bash -c "exec 3<>/dev/tcp/${VNC_HOST}/${VNC_PORT}" 2>/dev/null; then
      VNC_READY=1
      break
    fi
    sleep 0.25
  done
  if [ "$VNC_READY" = "1" ]; then
    echo "[start] VNC ready on TCP ${VNC_HOST}:${VNC_PORT} (/novnc.html -> /websockify)"
  else
    echo "[start] WARNING: x11vnc did not open TCP ${VNC_HOST}:${VNC_PORT} (see /tmp/x11vnc.log)" >&2
    tail -n 60 /tmp/x11vnc.log >&2 2>/dev/null || true
  fi
else
  echo "[start] noVNC disabled (ENABLE_NOVNC=0)"
fi

if [ "$ENABLE_TTYD" != "0" ] && command -v ttyd >/dev/null 2>&1; then
  TTYD_ARGS=(-p "$TTYD_PORT" -i "$TTYD_HOST" -b "$TTYD_BASE_PATH" -P "$TTYD_PING_INTERVAL")
  if [ "$TTYD_MAX_CLIENTS" != "0" ]; then
    TTYD_ARGS+=(-m "$TTYD_MAX_CLIENTS")
  fi
  if [ "$TTYD_READONLY" != "1" ]; then
    TTYD_ARGS+=(-W)
  fi
  if [ "$TTYD_CHECK_ORIGIN" = "1" ]; then
    TTYD_ARGS+=(-O)
  fi
  if [ -n "${TTYD_CREDENTIALS:-}" ]; then
    TTYD_ARGS+=(-c "$TTYD_CREDENTIALS")
  fi
  echo "[start] launching ttyd on ${TTYD_HOST}:${TTYD_PORT} (base-path ${TTYD_BASE_PATH}, max-clients ${TTYD_MAX_CLIENTS})"
  # shellcheck disable=SC2086
  ttyd "${TTYD_ARGS[@]}" ${TTYD_SHELL} >/tmp/ttyd.log 2>&1 &
  TTYD_PID=$!

  TTYD_READY=0
  TTYD_CODE=""
  for i in $(seq 1 40); do
    TTYD_CODE="$(curl -s -o /dev/null -w '%{http_code}' "http://${TTYD_HOST}:${TTYD_PORT}${TTYD_BASE_PATH}/token" 2>/dev/null || true)"
    if [ "$TTYD_CODE" = "200" ] || [ "$TTYD_CODE" = "401" ]; then
      TTYD_READY=1
      break
    fi
    sleep 0.25
  done
  if [ "$TTYD_READY" = "1" ]; then
    echo "[start] ttyd ready at ${TTYD_BASE_PATH}/ (token endpoint HTTP ${TTYD_CODE})"
  else
    echo "[start] WARNING: ttyd did not become ready on ${TTYD_HOST}:${TTYD_PORT}${TTYD_BASE_PATH} (last HTTP ${TTYD_CODE:-none}; see /tmp/ttyd.log)" >&2
    tail -n 40 /tmp/ttyd.log >&2 2>/dev/null || true
  fi
elif [ "$ENABLE_TTYD" != "0" ]; then
  echo "[start] WARNING: ttyd binary not found (install ttyd or set ENABLE_TTYD=0)" >&2
fi

echo "[start] launching TypeScript server (dist/pty-server.js)"
exec node dist/pty-server.js
