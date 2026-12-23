# Skill: SpannerCG (shared / local code graph over MCP)

## When to use
- You need one shared code graph for a team (Google Cloud Spanner) or a single-machine graph (Spanner Omni), with exact source, call paths, and blast radius in one call.
- You want an agent (including OpenCode) to query onboarded repos via `spannercg_explore` without per-repo local indexing.

## Install / integrate
```bash
node --version          # requires ^22.16.0 or >=24.0.0
npm i -g @google-cloud/spannercg
spannercg --version
spannercg install --target opencode --location global --yes
```
Upstream: https://github.com/cloudspannerecosystem/spannercg.
`install.sh` performs both the CLI install and the OpenCode MCP + `AGENTS.md` wiring automatically (`--skip-spannercg` to skip).

## Connect to a graph
- Team shared instance (Google Cloud):
  ```bash
  gcloud auth application-default login
  spannercg connect
  ```
- Local single machine (no cloud project; requires Docker):
  ```bash
  docker run -d --name spannercg-omni --network host --cpus=4 \
    -v spannercg-omni:/spanner \
    us-docker.pkg.dev/spanner-omni/images/spanner-omni:2026.r4-lts.1 start-single-server
  spannercg setup --backend omni        # endpoint localhost:15000 by default
  ```
  Use `--cpus=2` on memory-constrained machines (Spanner Omni recommends ~4 GB RAM per vCPU).

## Index a repo (platform/local graph owner)
```bash
cd /path/to/project
spannercg census
spannercg index --store-source
spannercg repos
```

## Query in an agent
- MCP tool: `spannercg_explore` (returns verbatim line-numbered source, call paths, and blast radius).
- Shell: `spannercg explore "<question>"`.
- Pass `projectPath` for another local indexed repo, or `repo` for a repo served by the shared instance.
- If no `spannercg.json` / `.spannercg/` exists locally and no shared instance is configured, use built-in tools instead — indexing is the user's decision.

## Config / verification
- `~/.config/spannercg/config.json` — instance/backend coordinates (never committed).
- `~/.config/opencode/opencode.json` — `mcp.spannercg` server entry.
- `~/.config/opencode/AGENTS.md` — `SPANNERCG_START/END` instructions block.
- Verify wiring: `spannercg install --print-config opencode`; remove: `spannercg uninstall`.

## Notes
- Complements CodeGraph (`@colbymchenry/codegraph`): CodeGraph is a local per-repo graph; SpannerCG shares one graph across repos/engineers, optionally on local Spanner Omni.
- SpannerCG MCP entry uses `spannercg serve --mcp`; restart your agent session after installing so MCP config is loaded.
