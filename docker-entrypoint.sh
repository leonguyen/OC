#!/usr/bin/env bash
set -euo pipefail

# Compatibility entrypoint: delegate to the unified noVNC + terminal stack.
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$script_dir/terminal/start.sh" ]; then
  exec /bin/bash "$script_dir/terminal/start.sh" "$@"
elif [ -f /app/start.sh ]; then
  exec /bin/bash /app/start.sh "$@"
else
  echo "[docker-entrypoint] terminal/start.sh not found" >&2
  exit 1
fi
