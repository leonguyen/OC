#!/usr/bin/env bash
set -euo pipefail

export PATH="/root/.opencode/bin:/root/.local/bin:/usr/local/bin:${PATH}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/data/config}"
mkdir -p "${XDG_CONFIG_HOME}/opencode"

PORT="${PORT:-4096}"
HOST="${HOST:-0.0.0.0}"

# Prepare llmfit-selected fallback metadata/config (no Ollama pull/start by default).
# This keeps the image deployable on Render while still integrating llmfit selection.
if [ "${SETUP_LLMFIT_FALLBACK:-1}" = "1" ]; then
  ARGS=(--skip-opencode --skip-ollama --skip-wrapper)
  if [ -n "${LLMFIT_FALLBACK_MODEL_TAG:-}" ]; then
    ARGS+=(--model "${LLMFIT_FALLBACK_MODEL_TAG}")
  fi

  bash /app/install.sh "${ARGS[@]}" >/tmp/llmfit-setup.log 2>&1 || {
    echo "[entrypoint] llmfit setup failed; writing default fallback config" >&2
    DEFAULT_TAG="${LLMFIT_FALLBACK_MODEL_TAG:-qwen2.5-coder:1.5b}"
    cat > "${XDG_CONFIG_HOME}/opencode/llmfit-fallback.env" <<ENV
LLMFIT_FALLBACK_MODEL=ollama/${DEFAULT_TAG}
LLMFIT_FALLBACK_OLLAMA_TAG=${DEFAULT_TAG}
ENV
    # Minimal config so OpenCode has an explicit local-model hint if needed.
    if [ ! -f "${XDG_CONFIG_HOME}/opencode/opencode.json" ]; then
      cat > "${XDG_CONFIG_HOME}/opencode/opencode.json" <<JSON
{
  "\$schema": "https://opencode.ai/config.json",
  "llmfit": {
    "fallback_model": "ollama/${DEFAULT_TAG}",
    "selected_by": "default (llmfit setup unavailable)"
  }
}
JSON
    fi
  }
fi

# Render health checks / web deploy: serve OpenCode web+API.
if [ "${1:-serve}" = "serve" ]; then
  exec opencode serve --hostname "$HOST" --port "$PORT"
fi

# Allow running arbitrary commands (e.g. opencode run ...)
exec "$@"
