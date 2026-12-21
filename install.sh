#!/usr/bin/env bash
# Runs BOTH OpenCode install methods in order:
#   1) curl -fsSL https://opencode.ai/v2/install | bash
#   2) npm install -g @opencode/cli
# Usage: bash install.sh
set -uo pipefail

log()  { printf '\033[1;34m[install]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }

export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$HOME/bin:$HOME/.npm-global/bin:$PATH"

CURL_OK=0
NPM_OK=0

# --- Step 1: curl installer ---------------------------------------------------
if have curl; then
  log "Step 1: curl -fsSL https://opencode.ai/v2/install | bash"
  if curl -fsSL https://opencode.ai/v2/install | bash; then
    CURL_OK=1
  else
    warn "Step 1 failed."
  fi
else
  warn "curl not found, skipping step 1."
fi

# --- Step 2: npm install ------------------------------------------------------
if have npm; then
  log "Step 2: npm install -g @opencode/cli"
  if npm install -g @opencode/cli --foreground-scripts --ignore-scripts=false; then
    NPM_OK=1
  else
    warn "Global install failed (likely permissions). Retrying with ~/.npm-global"
    mkdir -p "$HOME/.npm-global"
    if npm install -g @opencode/cli --prefix "$HOME/.npm-global" --foreground-scripts --ignore-scripts=false; then
      NPM_OK=1
      log "Add to your shell profile: export PATH=\"\$HOME/.npm-global/bin:\$PATH\""
    else
      warn "Step 2 failed."
    fi
  fi
else
  warn "npm not found, skipping step 2 (install Node.js: https://nodejs.org)."
fi

# --- Summary ------------------------------------------------------------------
hash -r
echo
log "Summary: curl installer = $([ $CURL_OK = 1 ] && echo OK || echo FAILED), npm install = $([ $NPM_OK = 1 ] && echo OK || echo FAILED)"
if have opencode; then
  log "opencode found at: $(command -v opencode)"
  opencode --version 2>/dev/null || true
else
  warn "'opencode' not found on PATH. Open a new shell or add the install dir to PATH."
  exit 1
fi
