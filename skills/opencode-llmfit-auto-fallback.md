# Skill: Auto-fallback fittable local coder model for OpenCode (llmfit)

## When to use
- OpenCode free/cloud tokens/quota are exhausted and you need an automatic local fallback.
- You need to pick a model that actually fits the current machine (CPU/RAM/GPU) and wire it into OpenCode.

## Prereqs
- `opencode` installed (`opencode --version`).
- `llmfit` installed (https://github.com/AlexsJones/llmfit). Quick: `curl -fsSL https://llmfit.axjns.dev/install.sh | sh`
- Linux shell, `python3`, `curl`.

## 1) Detect hardware + pick a fittable coder model
```bash
llmfit system
llmfit recommend --json --limit 5
# machine-readable candidates (runnable, scored). Prefer small coding-capable <=6GB on CPU-only boxes:
llmfit fit --json --limit 200 | python3 -c '
import json,sys
d=json.load(sys.stdin); ms=d.get("models",d) if isinstance(d,dict) else d
for m in ms:
  if not m.get("runnable"): continue
  mem=m.get("memory_required_gb") or 999
  name=(m.get("name") or ""); uc=(m.get("use_case") or "")
  coder=any(k in (name+" "+uc).lower() for k in ["coder","code","starcoder","codestral","devstral"])
  if mem<=6: print(mem, m.get("score"), m.get("ollama_name"), name, "|", uc)
' | sort -n | head
```
Pick an `ollama_name` you can pull (e.g. `qwen2.5-coder:1.5b`). On a 12GB-RAM, 2-vCPU, no-GPU machine, `qwen2.5-coder:1.5b` (~1GB) is a safe default.

## 2) Install & start Ollama (local provider)
```bash
# install (needs zstd on minimal images)
command -v zstd >/dev/null || (apt-get update && apt-get install -y zstd)
command -v ollama >/dev/null || curl -fsSL https://ollama.com/install.sh | sh
# start server (no systemd in containers)
curl -fsS http://127.0.0.1:11434/api/tags >/dev/null 2>&1 || nohup ollama serve >/tmp/ollama-serve.log 2>&1 &
# wait ready
for i in $(seq 1 30); do curl -fsS http://127.0.0.1:11434/api/tags >/dev/null 2>&1 && break; sleep 1; done
```

## 3) Pull the model and smoke-test it
```bash
ollama pull qwen2.5-coder:1.5b
ollama list
curl -s http://127.0.0.1:11434/api/generate -d '{"model":"qwen2.5-coder:1.5b","prompt":"Reply with exactly: OK","stream":false,"options":{"num_predict":8}}'
```
Expect a response containing `OK`.

## 4) Configure OpenCode to use the local model
Edit `~/.config/opencode/opencode.json` (or `$OPENCODE_CONFIG`):
```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": { "providerID": "ollama", "model": "qwen2.5-coder:1.5b" },
  "providers": {
    "ollama": { "name": "Ollama (local)", "settings": { "baseURL": "http://127.0.0.1:11434/v1" } }
  },
  "llmfit": {
    "fallback_model": "ollama/qwen2.5-coder:1.5b",
    "selected_by": "llmfit fit --json (coding-capable, <=6GB)",
    "model_set_by_llmfit": true
  }
}
```
Verify config parses / is seen:
```bash
opencode debug config
```

## 5) Test via OpenCode (end-to-end)
```bash
opencode run --model ollama/qwen2.5-coder:1.5b "Reply with exactly: OK"
```
Expected: output includes `OK` (and the selected model). This confirms the OpenCode -> Ollama local path works.

## 6) Make it automatic on free-token/quota exhaustion
OpenCode (v2.x) has no built-in "on quota exhausted switch model" hook, so use a wrapper.

`/usr/local/bin/opencode-llmfit-fallback` (selector/configurator): runs `llmfit fit --json` to pick a runnable coding model (prefers coder + `memory_required_gb <= 6` + ollama-pullable), ensures Ollama is running, pulls the model if missing, then rewrites `opencode.json` to the selected `ollama/<tag>` and records metadata in `~/.config/opencode/llmfit-fallback.env`.

`/usr/local/bin/opencode-auto` (auto-fallback wrapper):
```bash
#!/usr/bin/env bash
set -uo pipefail
REAL_OPENCODE="$(command -v opencode)"
LOG="$(mktemp /tmp/opencode-auto.XXXXXX.log)"
"$REAL_OPENCODE" "$@" 2>&1 | tee "$LOG"; code=${PIPESTATUS[0]}
[ $code -eq 0 ] && { rm -f "$LOG"; exit 0; }
if grep -Eqi "insufficient_quota|quota exceeded|out of (free )?tokens?|free token|rate limit|too many requests|402|billing|credit|exceeded.*limit|no remaining" "$LOG"; then
  echo "[opencode-auto] quota/token exhaustion detected -> llmfit local fallback" >&2
  /usr/local/bin/opencode-llmfit-fallback >&2 || { rm -f "$LOG"; exit $code; }
  source "$HOME/.config/opencode/llmfit-fallback.env" 2>/dev/null || true
  rm -f "$LOG"
  exec "$REAL_OPENCODE" --model "${LLMFIT_FALLBACK_MODEL:-ollama/qwen2.5-coder:1.5b}" "$@"
fi
rm -f "$LOG"; exit $code
```
Usage:
```bash
opencode-llmfit-fallback          # force select+configure now
opencode-auto run "..."            # normal, but auto-falls back on quota exhaustion
# optional: alias opencode=opencode-auto
```

## Verification checklist
- `ollama list` shows the pulled model.
- `curl .../api/generate` returns `OK`.
- `opencode run --model ollama/<tag> "Reply with exactly: OK"` returns `OK`.
- `opencode debug config` shows `model.providerID=ollama` and the selected model.
- `opencode-llmfit-fallback` re-runs idempotently and refreshes the selection.

## Notes / caveats
- CPU-only machines are slow; prefer small models (1.5B-3B). Keep `memory_required_gb` well below RAM.
- The wrapper matches common quota/token exhaustion strings (402/rate-limit/insufficient_quota/out of tokens/billing); real provider messages vary—extend the grep pattern if needed.
- `llmfit` recommends by hardware fit; filter to coding-capable + ollama-pullable tags for an unattended fallback.
- Re-run `opencode-llmfit-fallback` after hardware/model-catalog changes.
