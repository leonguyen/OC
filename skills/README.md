# eLO Skills

Task-focused markdown "skills" for agents and operators working in eLO environments. Each file describes when to use a tool, the exact commands to run, and the expected result.

## Available skills

| Skill | File | Use when |
| --- | --- | --- |
| OpenCode + llmfit fallback | [llmfit-opencode-fallback.md](./llmfit-opencode-fallback.md) | OpenCode hits token/quota/rate-limit/billing exhaustion, or you need a local hardware-fit coding model |
| OpenCode auto llmfit fallback (Ollama) | [opencode-llmfit-auto-fallback.md](./opencode-llmfit-auto-fallback.md) | Auto-detect quota/token exhaustion, pick a fittable local coder model via llmfit, wire OpenCode to Ollama, and verify end-to-end |
| CodeGraph code intelligence | [codegraph.md](./codegraph.md) | You need to understand/navigate a codebase (callers, impact, context) with fewer grep/read rounds |
| SpannerCG shared/local graph | [spannercg.md](./spannercg.md) | You need a shared team code graph (Cloud Spanner) or local Spanner Omni graph via MCP |
| Graphify knowledge graph | [graphify.md](./graphify.md) | You need a queryable graph/report of a repo, docs, or mixed corpus |
| eLO web terminal ops | [elo-terminal.md](./elo-terminal.md) | You need to run, debug, or deploy the eLO ttyd/noVNC web terminal service |
| DALSD noVNC on Docker/Render | [dalsd-novnc-render.md](./dalsd-novnc-render.md) | You need DALSD-style Xvfb+x11vnc+noVNC/websockify integration on Docker/Render single-port deployment |
| Docker/noVNC integration checklist | [elo-docker-novnc-integration.md](./elo-docker-novnc-integration.md) | You are changing Dockerfile/start.sh/render.yaml noVNC or ttyd wiring and need a sync checklist |

## Conventions

- Prefer the smallest command that proves the result.
- Do not guess model IDs; detect/select with `llmfit` and verify with the runtime (`ollama list`, `opencode models`).
- For code understanding in indexed repos, prefer CodeGraph (`codegraph explore` / MCP `codegraph_*_explore`) or SpannerCG (`spannercg explore` / MCP `spannercg_explore`) before broad grep/read loops; use Graphify for corpus-level graphs/reports.
- Treat credentials/tokens as secrets; never print or commit them.
