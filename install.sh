#!/usr/bin/env bash
# Auto-installer for OpenCode (tries V2, then falls back to V1).
# Usage: bash install.sh
set -uo pipefail

V2_CURL="https://opencode.ai/v2/install"
V2_NPM="@opencode/cli"
V1_CURL="https://opencode.ai/install"
V1_NPM="opencode-ai"

log()  { printf '\033[1;34m[install]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

export PATH="$HOME/.opencode/bin:$HOME/.local/bin:$HOME/bin:$HOME/.npm-global/bin:$PATH"

ok() { hash -r; have opencode; }

done_msg() {
  log "Success: $1"
  log "Location: $(command -v opencode)"
  opencode --version 2>/dev/null || true
  exit 0
}

# Run curl installer
try_curl() {
  have curl || { warn "curl not found"; return 1; }
  log "curl -fsSL $1 | bash"
  curl -fsSL "$1" | bash && ok
}

# Run npm install (scripts must be enabled: the package uses a postinstall step)
try_npm() {
  have npm || { warn "npm not found (install Node.js: https://nodejs.org)"; return 1; }
  log "npm install -g $1"
  if npm install -g "$1" --foreground-scripts --ignore-scripts=false && ok; then
    return 0
  fi
  warn "Global install failed (likely permissions). Retrying with user prefix ~/.npm-global"
  mkdir -p "$HOME/.npm-global"
  npm install -g "$1" --prefix "$HOME/.npm-global" --foreground-scripts --ignore-scripts=false \
    && ok && log "Add to your shell profile: export PATH=\"\$HOME/.npm-global/bin:\$PATH\""
}

if ok; then
  log "opencode already installed: $(command -v opencode)"
  opencode --version 2>/dev/null || true
  exit 0
fi

try_curl "$V2_CURL" && done_msg "V2 via curl"
try_npm  "$V2_NPM"  && done_msg "V2 via npm ($V2_NPM)"

warn "V2 methods failed, falling back to OpenCode 1."
try_curl "$V1_CURL" && done_msg "V1 via curl"
try_npm  "$V1_NPM"  && done_msg "V1 via npm ($V1_NPM)"

fail "All installation methods failed. Check the errors above (Node version, network, permissions)."
