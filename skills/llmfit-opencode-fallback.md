# Skill: OpenCode + llmfit local fallback

## When to use
- `opencode run ...` fails with token/quota/rate-limit/billing exhaustion (e.g. 402/429, "quota exceeded", "insufficient credits", "rate limit").
- You want OpenCode to keep working by retrying against a local model that fits the current machine.
- You need to select a hardware-appropriate local coding model.

## What this integrates
- **OpenCode** install (curl installer + `npm i -g @opencode/cli`).
- **llmfit** (AlexsJones/llmfit) to detect hardware and recommend a fitting model.
- **Ollama** local runtime + pulled model.
- An `opencode` wrapper that auto-retries **non-interactive** `opencode run ...` with the selected local Ollama model when quota/token errors are detected.
- OpenCode config fallback metadata (`~/.config/opencode/opencode.json` and `~/.config/opencode/llmfit-fallback.env`).

Source installer: `install.sh` (this repo) / upstream reference: https://github.com/AlexsJones/llmfit.

## Install / integrate
```bash
bash install.sh
# options:
#   --local            install llmfit to ~/.local/bin (no sudo)
#   --skip-opencode    skip OpenCode install
#   --skip-llmfit      skip llmfit install
#   --skip-ollama      skip ollama install/start/pull
#   --model <tag>      force Ollama model tag (e.g. qwen2.5-coder:7b)
#   --dry-run          show actions only
```

## Verify
```bash
opencode --version
llmfit --version
ollama --version
ollama list
llmfit recommend --json --use-case coding --limit 5
```

## Test local model (direct)
```bash
ollama run qwen2.5-coder:1.5b "Write a Python function that returns factorial(n). Reply with code only."
```

## Test OpenCode with local model
```bash
opencode run -m ollama/qwen2.5-coder:1.5b "Reply with exactly: LOCAL_OK"
```

## How fallback behaves
- Wrapper path: `opencode` (real binary preserved as `opencode.real`).
- Triggers only for `opencode run ...` (non-interactive/automatable).
- Detects exhaustion heuristically from output (quota/rate-limit/billing/402/429/token-limit signals).
- Retries as: `opencode -m <LLMFIT_FALLBACK_MODEL> run ...`.
- If user passes `-m/--model`, wrapper does **not** override.
- Interactive TUI is passed through (no auto-override); choose model manually:
  ```bash
  opencode -m ollama/qwen2.5-coder:1.5b
  ```

## Config
- `~/.config/opencode/opencode.json` — provider/model + `llmfit` fallback metadata.
- `~/.config/opencode/llmfit-fallback.env` — `LLMFIT_FALLBACK_MODEL`, `LLMFIT_FALLBACK_OLLAMA_TAG`.

## Troubleshooting
- `npm error Error: EACCES: permission denied, mkdir '/usr/local/lib/node_modules/@opencode'`:
  - `install.sh` now auto-selects a user-writable npm global prefix (`~/.npm-global`) and exports `npm_config_prefix` before installing, so non-root installs avoid `/usr/local` permissions.
  - Add the bin dir to your shell profile and start a new shell:
    ```bash
    echo 'export PATH="$HOME/.npm-global/bin:$PATH"' >> ~/.bashrc
    export PATH="$HOME/.npm-global/bin:$PATH"
    ```
  - Re-run `bash install.sh` (or install directly: `npm install -g --prefix "$HOME/.npm-global" @opencode/cli`).
- `ollama` not responding: `ollama serve` (or start service) then `curl http://127.0.0.1:11434/api/tags`.
- Model too large / slow: pick a smaller tag from `llmfit recommend --use-case coding` and rerun `install.sh --model <tag>`.
- Check real binary/wrapper: `which -a opencode && head -5 $(which opencode)`.
