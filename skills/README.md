# eLO Skills

Task-focused markdown "skills" for agents and operators working in eLO environments. Each file describes when to use a tool, the exact commands to run, and the expected result.

## Available skills

| Skill | File | Use when |
| --- | --- | --- |
| OpenCode + llmfit fallback | [llmfit-opencode-fallback.md](./llmfit-opencode-fallback.md) | OpenCode hits token/quota/rate-limit/billing exhaustion, or you need a local hardware-fit coding model |
| CodeGraph code intelligence | [codegraph.md](./codegraph.md) | You need to understand/navigate a codebase (callers, impact, context) with fewer grep/read rounds |
| Graphify knowledge graph | [graphify.md](./graphify.md) | You need a queryable graph/report of a repo, docs, or mixed corpus |
| eLO web terminal ops | [elo-terminal.md](./elo-terminal.md) | You need to run, debug, or deploy the eLO ttyd/noVNC web terminal service |

## Conventions

- Prefer the smallest command that proves the result.
- Do not guess model IDs; detect/select with `llmfit` and verify with the runtime (`ollama list`, `opencode models`).
- For code understanding in indexed repos, prefer CodeGraph (`codegraph explore` / MCP `codegraph_*_explore`) before broad grep/read loops.
- Treat credentials/tokens as secrets; never print or commit them.
