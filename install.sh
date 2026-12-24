#!/usr/bin/env bash
# install.sh - Install OpenCode (OC flow) + llmfit-based local fallback + code intelligence tools.
#
# Integrates:
#   - OpenCode install flow from https://raw.githubusercontent.com/leonguyen/OC/refs/heads/main/install.sh
#   - Local "fittable" coder LLM fallback selection via https://github.com/AlexsJones/llmfit
#   - CodeGraph (code knowledge graph / MCP) via https://github.com/colbymchenry/codegraph
#   - SpannerCG (shared/Omni code graph + MCP) via https://github.com/cloudspannerecosystem/spannercg
#   - Graphify (repo/docs knowledge graph) via https://github.com/Graphify-Labs/graphify
#
# Behavior:
#   1) Installs OpenCode (curl installer + npm @opencode/cli) [same as OC install.sh]
#   2) Installs llmfit (hardware-aware model picker)
#   3) Picks best local coding model that fits this machine (llmfit recommend)
#   4) Ensures Ollama is installed/running and pulls the selected model
#   5) Writes OpenCode global config fallback metadata/provider settings
#   6) Installs an `opencode` wrapper that auto-retries on token/quota/rate-limit errors
#      with the selected local model (for `opencode run ...` / non-interactive automation)
#   7) Installs CodeGraph CLI and wires it into OpenCode (MCP + instructions) when available
#   8) Installs SpannerCG CLI (@google-cloud/spannercg) and wires its MCP into OpenCode
#   9) Installs Graphify CLI (graphifyy) and wires its skill into OpenCode when uv/pipx available
#  10) Installs eLO skill markdown guides into OpenCode skills/
#
# Usage:
#   bash install.sh
#   bash install.sh --local                 # install llmfit to ~/.local/bin (no sudo)
#   bash install.sh --skip-opencode         # skip OpenCode install steps
#   bash install.sh --skip-llmfit           # skip llmfit install (assume present)
#   bash install.sh --skip-ollama           # skip ollama install/start/pull
#   bash install.sh --skip-codegraph        # skip CodeGraph install/config
#   bash install.sh --skip-spannercg        # skip SpannerCG install/config
#   bash install.sh --skip-graphify         # skip Graphify install/wiring
#   bash install.sh --model qwen2.5-coder:7b  # force Ollama model tag
#   bash install.sh --dry-run
#
# Notes:
# - Non-root installs automatically use ~/.npm-global (via npm_config_prefix) to avoid
#   EACCES on /usr/local/lib/node_modules; add ~/.npm-global/bin to your shell PATH.
# - OpenCode auto-discovers local Ollama at http://127.0.0.1:11434.
# - "Out of token/quota" is detected heuristically from output (quota/rate-limit/billing/429/402/etc).
# - The wrapper preserves the real opencode binary as `opencode.real`.
# - CodeGraph/SpannerCG/Graphify indexes are per-project; this script only installs/wires the tools.
# - SpannerCG can use Google Cloud Spanner or local Spanner Omni (`spannercg setup --backend omni`).

set -uo pipefail

REPO_LLMFIT="AlexsJones/llmfit"
LLMFIT_LOCAL=""
SKIP_OPENCODE=""
SKIP_LLMFIT=""
SKIP_OLLAMA=""
SKIP_CODEGRAPH=""
SKIP_SPANNERCG=""
SKIP_GRAPHIFY=""
SKIP_SKILLS=""
DRY_RUN=""
FORCED_MODEL=""

OPENCODE_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
OPENCODE_CONFIG="$OPENCODE_CONFIG_DIR/opencode.json"
FALLBACK_ENV="$OPENCODE_CONFIG_DIR/llmfit-fallback.env"

info() { printf '\033[1;34m[install]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

run() {
  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] %s\n' "$*"
    return 0
  fi
  eval "$@"
}

usage() {
  cat <<'USAGE'
Usage: install.sh [OPTIONS]

Options:
  --local            Install llmfit to ~/.local/bin (no sudo)
  --skip-opencode    Skip OpenCode install steps (curl + npm)
  --skip-llmfit      Skip llmfit install (assume already installed)
  --skip-ollama      Skip Ollama install/start/pull
  --skip-codegraph   Skip CodeGraph install/config
  --skip-spannercg   Skip SpannerCG install/config
  --skip-graphify    Skip Graphify install/wiring
  --skip-skills      Skip installing skill markdown files
  --model TAG        Force an Ollama model tag (e.g. qwen2.5-coder:7b)
  --dry-run          Show actions without making changes
  -h, --help         Show this help
USAGE
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --local|-l) LLMFIT_LOCAL="1" ;;
      --skip-opencode) SKIP_OPENCODE="1" ;;
      --skip-llmfit) SKIP_LLMFIT="1" ;;
      --skip-ollama) SKIP_OLLAMA="1" ;;
      --skip-codegraph) SKIP_CODEGRAPH="1" ;;
      --skip-spannercg) SKIP_SPANNERCG="1" ;;
      --skip-graphify) SKIP_GRAPHIFY="1" ;;
      --skip-skills) SKIP_SKILLS="1" ;;
      --model) shift; [ $# -gt 0 ] || err "--model requires a value"; FORCED_MODEL="$1" ;;
      --dry-run) DRY_RUN="1" ;;
      -h|--help) usage; exit 0 ;;
      *) warn "Unknown option: $1" ;;
    esac
    shift
  done
}

need() {
  have "$1" || err "Required tool '$1' not found. Please install it and try again."
}

NPM_PREFIX_USER="$HOME/.npm-global"

# Avoid EACCES on /usr/local/lib/node_modules for non-root users by choosing a
# user-writable npm global prefix up front and exporting it to child installers.
setup_npm_prefix() {
  if ! have npm; then
    return 0
  fi
  export PATH="$NPM_PREFIX_USER/bin:$HOME/.opencode/bin:$HOME/.local/bin:$HOME/bin:$PATH"
  local sys_root
  sys_root="$(npm root -g 2>/dev/null || echo /usr/local/lib/node_modules)"
  if [ -n "${npm_config_prefix:-}" ]; then
    info "Using configured npm prefix: $npm_config_prefix"
  elif [ -w "$sys_root" ]; then
    : # system global prefix is writable (e.g. root)
  else
    mkdir -p "$NPM_PREFIX_USER/bin"
    export npm_config_prefix="$NPM_PREFIX_USER"
    info "Using user-writable npm prefix: $NPM_PREFIX_USER (avoids /usr/local EACCES)"
    info "Add to your shell profile: export PATH=\"\$HOME/.npm-global/bin:\$PATH\""
  fi
}

npm_global_install() {
  local label="$1"; shift
  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] npm install -g %s\n' "$*"
    return 0
  fi
  if npm install -g "$@"; then
    return 0
  fi
  warn "${label} global npm install failed (likely EACCES on /usr/local). Retrying with ~/.npm-global"
  mkdir -p "$NPM_PREFIX_USER/bin"
  export npm_config_prefix="$NPM_PREFIX_USER"
  export PATH="$NPM_PREFIX_USER/bin:$PATH"
  npm install -g --prefix "$NPM_PREFIX_USER" "$@"
}

# --- Step 1: install OpenCode (from OC install.sh) ----------------------------
install_opencode_oc() {
  if [ -n "$SKIP_OPENCODE" ]; then
    info "Skipping OpenCode install (--skip-opencode)"
    return
  fi

  setup_npm_prefix

  local curl_ok=0
  local npm_ok=0

  if have curl; then
    info "Step 1/2: Install OpenCode via curl installer (https://opencode.ai/v2/install)"
    if [ -n "$DRY_RUN" ]; then
      printf '  [dry-run] curl -fsSL https://opencode.ai/v2/install | bash\n'
      curl_ok=1
    else
      if curl -fsSL https://opencode.ai/v2/install | bash; then
        curl_ok=1
      else
        warn "OpenCode curl installer failed."
      fi
    fi
  else
    warn "curl not found, skipping OpenCode curl installer."
  fi

  if have npm; then
    info "Step 2/2: Install OpenCode via npm (@opencode/cli)"
    if npm_global_install "OpenCode" @opencode/cli --foreground-scripts --ignore-scripts=false; then
      npm_ok=1
    else
      warn "OpenCode npm install failed."
    fi
  else
    warn "npm not found, skipping OpenCode npm install (install Node.js: https://nodejs.org)."
  fi

  hash -r 2>/dev/null || true
  info "OpenCode install summary: curl=$([ $curl_ok = 1 ] && echo OK || echo FAILED), npm=$([ $npm_ok = 1 ] && echo OK || echo FAILED)"
  if have opencode; then
    info "opencode found at: $(command -v opencode)"
    opencode --version 2>/dev/null || true
  else
    warn "'opencode' not found on PATH after install steps. Continuing (wrapper/config can still be prepared)."
  fi
}

# --- Step 2: install llmfit ---------------------------------------------------
install_llmfit() {
  if [ -n "$SKIP_LLMFIT" ]; then
    info "Skipping llmfit install (--skip-llmfit)"
    return
  fi
  if have llmfit; then
    info "llmfit already installed: $(command -v llmfit)"
    return
  fi
  need curl
  info "Installing llmfit (hardware-aware local model selector)..."
  local args=""
  [ -n "$LLMFIT_LOCAL" ] && args="--local"
  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] curl -fsSL https://raw.githubusercontent.com/%s/main/install.sh | sh -s -- %s\n' "$REPO_LLMFIT" "$args"
    return
  fi
  # shellcheck disable=SC2086
  curl -fsSL "https://raw.githubusercontent.com/${REPO_LLMFIT}/main/install.sh" | sh -s -- $args
}

# --- Step 3: pick fallback model ----------------------------------------------
map_to_ollama_tag() {
  local name="$1"
  local lower
  lower="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"

  case "$lower" in
    *deepseek-r1-distill-qwen-32b*) echo "deepseek-r1:32b" ;;
    *deepseek-r1-distill-qwen-14b*) echo "deepseek-r1:14b" ;;
    *deepseek-r1-distill-llama-8b*) echo "deepseek-r1:8b" ;;
    *deepseek-r1-distill-qwen-7b*)  echo "deepseek-r1:7b" ;;
    *deepseek-r1-distill-qwen-1.5b*) echo "deepseek-r1:1.5b" ;;
    *deepseek-coder-v2-lite*)       echo "deepseek-coder-v2:16b-lite-instruct-q4_K_M" ;;
    *deepseek-coder-v2*)            echo "deepseek-coder-v2:236b" ;;
    *qwen2.5-coder-32b*)            echo "qwen2.5-coder:32b" ;;
    *qwen2.5-coder-14b*)            echo "qwen2.5-coder:14b" ;;
    *qwen2.5-coder-7b*)             echo "qwen2.5-coder:7b" ;;
    *qwen2.5-coder-3b*)             echo "qwen2.5-coder:3b" ;;
    *qwen2.5-coder-1.5b*)           echo "qwen2.5-coder:1.5b" ;;
    *qwen2.5-coder-0.5b*)           echo "qwen2.5-coder:0.5b" ;;
    *qwen3-coder*30b*)              echo "qwen3-coder:30b" ;;
    *qwen3-coder*14b*)              echo "qwen3-coder:14b" ;;
    *qwen3-coder*8b*)               echo "qwen3-coder:8b" ;;
    *qwen3*32b*)                    echo "qwen3:32b" ;;
    *qwen3*14b*)                    echo "qwen3:14b" ;;
    *qwen3*8b*)                     echo "qwen3:8b" ;;
    *qwen3*4b*)                     echo "qwen3:4b" ;;
    *llama-3.3-70b*)                echo "llama3.3:70b" ;;
    *llama-3.1-8b*)                 echo "llama3.1:8b" ;;
    *llama-3.2-3b*)                 echo "llama3.2:3b" ;;
    *llama-3.2-1b*)                 echo "llama3.2:1b" ;;
    *mistral-7b*)                   echo "mistral:7b" ;;
    *mixtral-8x7b*)                 echo "mixtral:8x7b" ;;
    *phi-4-mini*)                   echo "phi4-mini" ;;
    *phi-4*)                        echo "phi4" ;;
    *phi-3-mini*)                   echo "phi3:mini" ;;
    *gemma-2-9b*)                   echo "gemma2:9b" ;;
    *gemma-2-2b*)                   echo "gemma2:2b" ;;
    *codegemma-7b*)                 echo "codegemma:7b" ;;
    *codestral*)                    echo "codestral:22b" ;;
    *starcoder2-15b*)               echo "starcoder2:15b" ;;
    *starcoder2-7b*)                echo "starcoder2:7b" ;;
    *starcoder2-3b*)                echo "starcoder2:3b" ;;
    *)
      # Generic fallback: derive a plausible ollama tag from model name.
      local base size
      base="$(printf '%s' "$name" | awk -F/ '{print $NF}' | tr '[:upper:]' '[:lower:]')"
      base="$(printf '%s' "$base" | sed -E 's/[^a-z0-9.]+/-/g; s/^-+//; s/-+$//')"
      size="$(printf '%s' "$base" | grep -Eo '[0-9]+(\.[0-9]+)?b' | head -1 || true)"
      if [ -n "$size" ]; then
        printf '%s\n' "$base" | sed -E "s/-?${size}.*//; s/-+$//" | awk -v s="$size" '{if($0=="") $0="local-model"; print $0 ":" s}'
      else
        printf '%s\n' "$base"
      fi
      ;;
  esac
}

pick_model() {
  if [ -n "$FORCED_MODEL" ]; then
    echo "$FORCED_MODEL"
    return
  fi

  if ! have llmfit; then
    warn "llmfit not found; falling back to default local coding model qwen2.5-coder:7b"
    echo "qwen2.5-coder:7b"
    return
  fi

  info "Detecting hardware and selecting best fittable coding model via llmfit..." >&2
  local json name tag
  json="$(llmfit recommend --json --use-case coding --limit 10 2>/dev/null || true)"
  [ -n "$json" ] || json="$(llmfit recommend --json --limit 10 2>/dev/null || true)"
  if [ -z "$json" ]; then
    warn "llmfit returned no recommendations; using default qwen2.5-coder:7b" >&2
    echo "qwen2.5-coder:7b"
    return
  fi

  name="$(printf '%s' "$json" | python3 -c '
import json,sys
try:
    data=json.load(sys.stdin)
except Exception:
    sys.exit(1)
models=data.get("models", data if isinstance(data, list) else [])
for m in models:
    fit=str(m.get("fit_level","" )).lower()
    if fit in ("perfect","good","marginal"):
        print(m.get("name",""))
        raise SystemExit(0)
if models:
    print(models[0].get("name",""))
' 2>/dev/null || true)"

  if [ -z "$name" ]; then
    warn "Could not parse llmfit output; using default qwen2.5-coder:7b" >&2
    echo "qwen2.5-coder:7b"
    return
  fi

  tag="$(map_to_ollama_tag "$name")"
  info "Selected llmfit model: $name" >&2
  info "Mapped Ollama tag:    $tag" >&2
  echo "$tag"
}

# --- Step 4: install/start Ollama and pull model ------------------------------
install_ollama() {
  if [ -n "$SKIP_OLLAMA" ]; then
    info "Skipping Ollama install/start (--skip-ollama)"
    return
  fi
  if have ollama; then
    info "Ollama already installed: $(command -v ollama)"
  else
    info "Installing Ollama..."
    if [ -n "$DRY_RUN" ]; then
      printf '  [dry-run] curl -fsSL https://ollama.com/install.sh | sh\n'
    else
      curl -fsSL https://ollama.com/install.sh | sh
    fi
  fi

  # Try to start ollama if not responding.
  if ! curl -fsS http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then
    info "Starting Ollama service..."
    if [ -n "$DRY_RUN" ]; then
      printf '  [dry-run] start ollama serve\n'
    else
      if have systemctl && systemctl list-unit-files 2>/dev/null | grep -q ollama; then
        sudo systemctl start ollama >/dev/null 2>&1 || nohup ollama serve >/tmp/ollama.log 2>&1 &
      else
        nohup ollama serve >/tmp/ollama.log 2>&1 &
      fi
      for _ in 1 2 3 4 5 6 7 8; do
        if curl -fsS http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then break; fi
        sleep 1
      done
    fi
  fi
}

pull_model() {
  local tag="$1"
  if [ -n "$SKIP_OLLAMA" ]; then
    info "Skipping model pull (--skip-ollama): $tag"
    return
  fi
  if ! have ollama; then
    warn "ollama not found; cannot pull $tag"
    return
  fi
  info "Pulling Ollama model: $tag (may take a while)..."
  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] ollama pull %s\n' "$tag"
  else
    ollama pull "$tag"
  fi
}

# --- Step 5: configure OpenCode ------------------------------------------------
write_opencode_config() {
  local tag="$1"
  info "Writing OpenCode fallback config..."
  run "mkdir -p '$OPENCODE_CONFIG_DIR'"

  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] update %s with ollama fallback model ollama/%s\n' "$OPENCODE_CONFIG" "$tag"
    printf '  [dry-run] write %s\n' "$FALLBACK_ENV"
    return
  fi

  # Always write fallback env (used by wrapper) even if config merge fails.
  cat > "$FALLBACK_ENV" <<ENV
# Auto-selected by llmfit (AlexsJones/llmfit) for OpenCode fallback
LLMFIT_FALLBACK_MODEL=ollama/${tag}
LLMFIT_FALLBACK_OLLAMA_TAG=${tag}
ENV

  # Merge into opencode.json safely. If existing config is JSONC/invalid JSON,
  # do NOT overwrite it (to avoid losing user settings/comments).
  if have python3; then
    python3 - "$OPENCODE_CONFIG" "$tag" <<'PY'
import json, os, sys
path, tag = sys.argv[1], sys.argv[2]
cfg = {}
if os.path.exists(path):
    try:
        with open(path) as f:
            cfg = json.load(f)
    except Exception as e:
        print(f"SKIP_JSON_MERGE:{e}")
        sys.exit(0)
    if not isinstance(cfg, dict):
        print("SKIP_JSON_MERGE:config root is not an object")
        sys.exit(0)
cfg.setdefault("$schema", "https://opencode.ai/config.json")
providers = cfg.setdefault("providers", {})
ollama = providers.setdefault("ollama", {})
ollama.setdefault("name", "Ollama (local)")
settings = ollama.setdefault("settings", {})
settings.setdefault("baseURL", "http://127.0.0.1:11434/v1")
meta = cfg.setdefault("llmfit", {})
meta["fallback_model"] = f"ollama/{tag}"
meta["selected_by"] = "llmfit recommend --use-case coding"
# Do not override an existing primary model; set local model only when unset.
if not cfg.get("model"):
    cfg["model"] = f"ollama/{tag}"
    meta["model_set_by_llmfit"] = True
tmp = path + ".tmp"
with open(tmp, 'w') as f:
    json.dump(cfg, f, indent=2)
    f.write('\n')
os.replace(tmp, path)
print("MERGED")
PY
  else
    warn "python3 not found; skipping JSON config merge (fallback env was written)."
  fi
}

# --- Step 6: install wrapper --------------------------------------------------

# --- Step 7: install CodeGraph (code intelligence / MCP) ----------------------
install_codegraph() {
  if [ -n "$SKIP_CODEGRAPH" ]; then
    info "Skipping CodeGraph install (--skip-codegraph)"
    return
  fi
  if ! have npm; then
    warn "npm not found; skipping CodeGraph install (install Node.js: https://nodejs.org)."
    return
  fi
  setup_npm_prefix
  if have codegraph; then
    info "CodeGraph already installed: $(command -v codegraph)"
  else
    info "Installing CodeGraph CLI (@colbymchenry/codegraph)..."
    npm_global_install "CodeGraph" @colbymchenry/codegraph --foreground-scripts || warn "CodeGraph npm install failed."
  fi
  hash -r 2>/dev/null || true
  if have codegraph; then
    info "codegraph found at: $(command -v codegraph)"
    codegraph --version 2>/dev/null || true
    # Wire MCP/instructions into OpenCode when present (non-interactive).
    if [ -n "$SKIP_OPENCODE" ] && ! have opencode; then
      info "OpenCode not present; skipping CodeGraph->OpenCode wiring."
    else
      info "Wiring CodeGraph into OpenCode (MCP + instructions)..."
      if [ -n "$DRY_RUN" ]; then
        printf '  [dry-run] codegraph install --target opencode --location global --yes\n'
      else
        codegraph install --target opencode --location global --yes || warn "CodeGraph OpenCode wiring failed (run: codegraph install --target opencode --location global --yes)."
      fi
    fi
  else
    warn "'codegraph' not found on PATH after install attempt."
  fi
}

# --- Step 8: install SpannerCG (shared/Omni code graph + MCP) -----------------
install_spannercg() {
  if [ -n "$SKIP_SPANNERCG" ]; then
    info "Skipping SpannerCG install (--skip-spannercg)"
    return
  fi
  if ! have npm; then
    warn "npm not found; skipping SpannerCG install (install Node.js 22.16+: https://nodejs.org)."
    return
  fi
  setup_npm_prefix
  if have spannercg; then
    info "SpannerCG already installed: $(command -v spannercg)"
  else
    info "Installing SpannerCG CLI (@google-cloud/spannercg)..."
    npm_global_install "SpannerCG" @google-cloud/spannercg || warn "SpannerCG npm install failed."
  fi
  hash -r 2>/dev/null || true
  if have spannercg; then
    info "spannercg found at: $(command -v spannercg)"
    spannercg --version 2>/dev/null || true
    if ! have opencode && [ ! -d "$OPENCODE_CONFIG_DIR" ]; then
      info "OpenCode not present; skipping SpannerCG->OpenCode wiring."
    else
      info "Wiring SpannerCG into OpenCode (MCP + instructions)..."
      if [ -n "$DRY_RUN" ]; then
        printf '  [dry-run] spannercg install --target opencode --location global --yes\n'
      else
        spannercg install --target opencode --location global --yes || warn "SpannerCG OpenCode wiring failed (run: spannercg install --target opencode --location global --yes)."
      fi
    fi
  else
    warn "'spannercg' not found on PATH after install attempt."
  fi
}

# --- Step 9: install Graphify (repo/docs knowledge graph) ---------------------
install_graphify() {
  if [ -n "$SKIP_GRAPHIFY" ]; then
    info "Skipping Graphify install (--skip-graphify)"
    return
  fi
  export PATH="$HOME/.local/bin:$PATH"
  if have graphify; then
    info "Graphify already installed: $(command -v graphify)"
  else
    if have uv; then
      info "Installing Graphify (graphifyy) via uv..."
      if [ -n "$DRY_RUN" ]; then
        printf '  [dry-run] uv tool install graphifyy\n'
      else
        uv tool install graphifyy || warn "Graphify (uv) install failed."
      fi
    elif have pipx; then
      info "Installing Graphify (graphifyy) via pipx..."
      if [ -n "$DRY_RUN" ]; then
        printf '  [dry-run] pipx install graphifyy\n'
      else
        pipx install graphifyy || warn "Graphify (pipx) install failed."
      fi
    else
      warn "uv/pipx not found; skipping Graphify install (install uv: https://astral.sh/uv or pipx)."
      return
    fi
  fi
  hash -r 2>/dev/null || true
  if have graphify; then
    info "graphify found at: $(command -v graphify)"
    graphify --version 2>/dev/null || true
    if ! have opencode && [ ! -d "$OPENCODE_CONFIG_DIR" ]; then
      info "OpenCode not present; skipping Graphify->OpenCode wiring."
    else
      info "Wiring Graphify skill into OpenCode..."
      if [ -n "$DRY_RUN" ]; then
        printf '  [dry-run] graphify install --platform opencode\n'
      else
        graphify install --platform opencode || warn "Graphify OpenCode wiring failed (run: graphify install --platform opencode)."
      fi
    fi
  else
    warn "'graphify' not found on PATH after install attempt (ensure ~/.local/bin is on PATH)."
  fi
}
install_wrapper() {
  local tag="$1"
  info "Installing OpenCode auto-fallback wrapper..."

  local real=""
  real="$(command -v opencode 2>/dev/null || true)"
  if [ -z "$real" ] && [ -x "$HOME/.opencode/bin/opencode" ]; then
    real="$HOME/.opencode/bin/opencode"
  fi
  if [ -z "$real" ] && [ -x /tools/node/bin/opencode ]; then
    real="/tools/node/bin/opencode"
  fi

  local target_dir=""
  if [ -n "$LLMFIT_LOCAL" ] || [ ! -w /usr/local/bin ]; then
    target_dir="$HOME/.local/bin"
  else
    target_dir="/usr/local/bin"
  fi
  run "mkdir -p '$target_dir'"

  local wrapper="$target_dir/opencode"
  local real_target="$target_dir/opencode.real"

  if [ -n "$real" ] && [ "$real" != "$wrapper" ] && [ "$real" != "$real_target" ]; then
    if [ -n "$DRY_RUN" ]; then
      printf '  [dry-run] preserve real opencode: %s -> %s\n' "$real" "$real_target"
    else
      if [ ! -e "$real_target" ]; then
        cp -f "$real" "$real_target" 2>/dev/null || cp "$(readlink -f "$real" 2>/dev/null || echo "$real")" "$real_target"
        chmod +x "$real_target" || true
      fi
    fi
  fi

  if [ -n "$DRY_RUN" ]; then
    printf '  [dry-run] install wrapper to %s (fallback=ollama/%s)\n' "$wrapper" "$tag"
    return
  fi

  cat > "$wrapper" <<'WRAP'
#!/usr/bin/env bash
# OpenCode wrapper: auto-fallback to a local llmfit-selected Ollama model
# when OpenCode fails due to token/quota/rate-limit/auth-billing exhaustion.
set -euo pipefail

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
REAL_OPENCODE=""
for c in "$(dirname "$0")/opencode.real" "$HOME/.local/bin/opencode.real" "/usr/local/bin/opencode.real" "$HOME/.npm-global/bin/opencode" "$HOME/.opencode/bin/opencode" "/tools/node/bin/opencode"; do
  if [ -x "$c" ]; then
    # avoid self
    if [ "$c" -ef "$0" ] 2>/dev/null; then continue; fi
    REAL_OPENCODE="$c"
    break
  fi
done
if [ -z "$REAL_OPENCODE" ]; then
  while IFS= read -r c; do
    [ -x "$c" ] || continue
    if [ "$c" -ef "$0" ] 2>/dev/null; then continue; fi
    REAL_OPENCODE="$c"
    break
  done < <(which -a opencode 2>/dev/null || true)
fi
[ -n "$REAL_OPENCODE" ] || { echo "opencode.real not found (wrapper: $SELF)" >&2; exit 127; }

FALLBACK_ENV="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/llmfit-fallback.env"
if [ -f "$FALLBACK_ENV" ]; then
  # shellcheck disable=SC1090
  . "$FALLBACK_ENV"
fi
FALLBACK_MODEL="${OPENCODE_FALLBACK_MODEL:-${LLMFIT_FALLBACK_MODEL:-}}"

# No fallback configured -> passthrough.
if [ -z "$FALLBACK_MODEL" ]; then
  exec "$REAL_OPENCODE" "$@"
fi

# User explicitly chose a model -> respect it.
for a in "$@"; do
  case "$a" in
    --model|-m|--model=*) exec "$REAL_OPENCODE" "$@" ;;
  esac
done

# Auto-fallback only for `run` (non-interactive / automatable) where we can
# detect failure and safely retry. Interactive TUI is passed through.
is_run=""
for a in "$@"; do
  if [ "$a" = "run" ]; then is_run="1"; break; fi
done
if [ -z "$is_run" ]; then
  exec "$REAL_OPENCODE" "$@"
fi

LOG="$(mktemp -t opencode-run.XXXXXX.log 2>/dev/null || echo "/tmp/opencode-run.$$.log")"
cleanup() { rm -f "$LOG"; }
trap cleanup EXIT

set +e
"$REAL_OPENCODE" "$@" 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}
set -e

if [ "$status" -eq 0 ]; then
  exit 0
fi

# Detect token/quota/rate-limit/billing exhaustion heuristically.
if grep -Eqi "out of token|insufficient.?quota|quota exceeded|rate.?limit|too many requests|billing|credit balance|insufficient.?credit|payment required|status.?code.?429|status.?code.?402|\\b429\\b|\\b402\\b|exceeded.*(quota|limit|budget|token)|token limit|context length exceeded" "$LOG"; then
  echo "" >&2
  echo "[llmfit-fallback] OpenCode failed due to token/quota/rate-limit exhaustion." >&2
  echo "[llmfit-fallback] Retrying with local hardware-fit model: $FALLBACK_MODEL" >&2
  echo "[llmfit-fallback] (model selected by llmfit: https://github.com/AlexsJones/llmfit)" >&2
  exec "$REAL_OPENCODE" -m "$FALLBACK_MODEL" "$@"
fi

exit "$status"
WRAP
  chmod +x "$wrapper"

  info "Wrapper installed: $wrapper"
  [ -e "$real_target" ] && info "Real opencode preserved as: $real_target"
  info "Fallback model: ollama/${tag}"

  case ":$PATH:" in
    *":$target_dir:"*) ;;
    *) warn "$target_dir is not on PATH. Add it: export PATH=\"$target_dir:\$PATH\"" ;;
  esac
}


# --- Step 9: install skill markdown files -------------------------------------
install_skills() {
  if [ -n "$SKIP_SKILLS" ]; then
    info "Skipping skill markdown install (--skip-skills)"
    return
  fi
  local src_dir=""
  # When run from the repo, copy bundled skills; otherwise fetch from GitHub.
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd 2>/dev/null || pwd)"
  if [ -d "$script_dir/skills" ]; then
    src_dir="$script_dir/skills"
  fi

  local dest="$OPENCODE_CONFIG_DIR/skills"
  info "Installing eLO skill markdown files to $dest ..."
  run "mkdir -p '$dest'"

  local files="README.md llmfit-opencode-fallback.md codegraph.md spannercg.md graphify.md elo-terminal.md dalsd-novnc-render.md elo-docker-novnc-integration.md"
  if [ -n "$DRY_RUN" ]; then
    if [ -n "$src_dir" ]; then
      printf '  [dry-run] copy skills from %s -> %s\n' "$src_dir" "$dest"
    else
      printf '  [dry-run] download skills from GitHub -> %s\n' "$dest"
    fi
    return
  fi

  local f
  for f in $files; do
    if [ -n "$src_dir" ] && [ -f "$src_dir/$f" ]; then
      cp -f "$src_dir/$f" "$dest/$f"
    else
      local url="https://raw.githubusercontent.com/leonguyen/eLO/main/skills/$f"
      if have curl; then
        curl -fsSL "$url" -o "$dest/$f" || warn "Failed to install skill: $f"
      elif have wget; then
        wget -qO "$dest/$f" "$url" || warn "Failed to install skill: $f"
      else
        warn "curl/wget not found; cannot download skill $f"
      fi
    fi
  done
  info "Skill files installed: $dest"
}

print_summary() {
  local tag="$1"
  cat <<EOF

Done.

Installed/integrated:
  - OpenCode (OC install flow): curl installer + npm @opencode/cli
  - llmfit: hardware-aware local model selection
  - Ollama local model fallback: ollama/${tag}
  - CodeGraph (code knowledge graph/MCP) + OpenCode wiring (if npm/opencode available)
  - SpannerCG (shared/Omni code graph/MCP) + OpenCode wiring (if npm/opencode available)
  - Graphify (graphifyy) knowledge-graph CLI + OpenCode skill wiring (if uv/pipx available)
  - eLO skill markdown files (skills/)

Config:
  - OpenCode config: $OPENCODE_CONFIG
  - Fallback env:    $FALLBACK_ENV
  - Skills:          $OPENCODE_CONFIG_DIR/skills/

How fallback works:
  - When \`opencode run ...\` fails with token/quota/rate-limit/billing errors
    (e.g. 402/429/quota exceeded/insufficient credits), the wrapper retries with:
      opencode -m ollama/${tag} run ...
  - Interactive TUI is not auto-overridden; choose the local model manually:
      opencode -m ollama/${tag}

Useful checks:
  llmfit --json system
  llmfit recommend --json --use-case coding --limit 5
  ollama list
  opencode models
  codegraph --version
  spannercg --version
  graphify --version
  ls ~/.config/opencode/skills/

EOF
}

main() {
  parse_args "$@"
  info "OC OpenCode installer + llmfit local fallback + CodeGraph/SpannerCG/Graphify integration"
  setup_npm_prefix
  install_opencode_oc
  install_llmfit
  local tag
  tag="$(pick_model)"
  install_ollama
  pull_model "$tag"
  write_opencode_config "$tag"
  install_wrapper "$tag"
  install_codegraph
  install_spannercg
  install_graphify
  install_skills
  print_summary "$tag"
}

main "$@"
