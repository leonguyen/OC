#!/usr/bin/env bash
# Auto-installer for OpenCode.
# Usage: curl -fsSL <url-to-this-script> | bash
set -euo pipefail

INSTALL_URL="https://opencode.ai/v2/install"
NPM_PACKAGE="@opencode/cli"

log()  { printf '\033[1;34m[install]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

installed() { have opencode; }

# Make sure common install dirs are on PATH for the checks below
export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"

if installed; then
  log "opencode is already installed: $(command -v opencode)"
  exit 0
fi

# --- Method 1: official curl installer ---------------------------------------
if have curl; then
  log "Trying curl installer: $INSTALL_URL"
  if curl -fsSL "$INSTALL_URL" | bash; then
    hash -r
    if installed; then
      log "Installed via curl installer."
      exit 0
    fi
    warn "Curl installer finished but 'opencode' was not found on PATH."
  else
    warn "Curl installer failed."
  fi
else
  warn "curl not found, skipping curl installer."
fi

# --- Method 2: npm fallback ---------------------------------------------------
if have npm; then
  log "Trying npm: npm install -g $NPM_PACKAGE"
  if npm install -g "$NPM_PACKAGE"; then
    hash -r
    log "Installed via npm."
    exit 0
  fi

  # No-root fallback: install into a user-level prefix
  warn "Global npm install failed (maybe permissions). Retrying with user prefix."
  mkdir -p "$HOME/.npm-global"
  npm config set prefix "$HOME/.npm-global"
  export PATH="$HOME/.npm-global/bin:$PATH"
  if npm install -g "$NPM_PACKAGE"; then
    log "Installed via npm into ~/.npm-global."
    log "Add to your shell profile: export PATH=\"\$HOME/.npm-global/bin:\$PATH\""
    exit 0
  fi
else
  warn "npm not found. Install Node.js first: https://nodejs.org"
fi

fail "All installation methods failed."
