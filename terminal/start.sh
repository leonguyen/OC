#!/usr/bin/env bash
set -euo pipefail

export DISPLAY="${DISPLAY:-:0}"
export SCREEN_RESOLUTION="${SCREEN_RESOLUTION:-1280x800}"
export SCREEN_DEPTH="${SCREEN_DEPTH:-24}"
export ENABLE_NOVNC="${ENABLE_NOVNC:-1}"
export NOVNC_DIR="${NOVNC_DIR:-/usr/share/novnc}"
export VNC_HOST="${VNC_HOST:-127.0.0.1}"
export VNC_PORT="${VNC_PORT:-5900}"
export SETUP_LLMFIT_FALLBACK="${SETUP_LLMFIT_FALLBACK:-1}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/data/config}"

mkdir -p "${HOME:-/tmp}/.vnc" /tmp/.X11-unix "${XDG_CONFIG_HOME}/opencode" 2>/dev/null || true

# Optional: prepare llmfit fallback metadata/config (no Ollama pull/start by default)
if [ "${SETUP_LLMFIT_FALLBACK}" = "1" ] && [ -x /app/install.sh ]; then
  ARGS=(--skip-opencode --skip-ollama --skip-wrapper)
  if [ -n "${LLMFIT_FALLBACK_MODEL_TAG:-}" ]; then
    ARGS+=(--model "${LLMFIT_FALLBACK_MODEL_TAG}")
  fi
  echo "[start] preparing llmfit fallback config (best-effort)"
  bash /app/install.sh "${ARGS[@]}" >/tmp/llmfit-setup.log 2>&1 || echo "[start] llmfit setup skipped/failed (see /tmp/llmfit-setup.log)"
fi

cleanup() {
  local pids=("${X11VNC_PID:-}" "${FLUXBOX_PID:-}" "${XVFB_PID:-}")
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

  for i in $(seq 1 20); do
    if [ -S "/tmp/.X11-unix/X${DISPLAY#:}" ] || xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then
      break
    fi
    sleep 0.2
  done

  echo "[start] launching fluxbox"
  fluxbox >/tmp/fluxbox.log 2>&1 &
  FLUXBOX_PID=$!

  echo "[start] launching x11vnc on ${VNC_HOST}:${VNC_PORT}"
  x11vnc -display "$DISPLAY" \
    -forever -shared \
    -rfbport "$VNC_PORT" \
    -localhost \
    -nopw \
    -noxdamage \
    -nowf \
    -quiet \
    >/tmp/x11vnc.log 2>&1 &
  X11VNC_PID=$!

  echo "[start] desktop: /novnc.html -> WebSocket /websockify -> TCP ${VNC_HOST}:${VNC_PORT}"
else
  echo "[start] noVNC disabled (ENABLE_NOVNC=0)"
fi

echo "[start] launching TypeScript server (dist/pty-server.js)"
exec node dist/pty-server.js
