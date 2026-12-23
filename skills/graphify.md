# Skill: Graphify (knowledge graph of repo/docs)

## When to use
- You need a queryable knowledge graph of a codebase (or docs/PDFs/mixed corpus) to trace connections, explain components, or review impact.
- You want a report (`GRAPH_REPORT.md`), graph (`graph.json`), and optional HTML view.

## Install
```bash
# recommended (uv)
uv tool install graphifyy
# or: pipx install graphifyy
graphify --version
```
Upstream: https://github.com/Graphify-Labs/graphify.

## Build a graph
```bash
cd /path/to/project
graphify .                  # or: graphify extract .
# outputs (default): graphify-out/graph.json, GRAPH_REPORT.md, graph.html
```

## Query / trace
```bash
graphify query "how does auth connect to the database?"
graphify explain "AuthService"
graphify path "AuthController" "UserRepository"
```

## Agent/skill install (optional)
```bash
graphify install                 # default platform
graphify install --platform opencode   # OpenCode skill + tool hook
graphify install --platform codex
graphify claude install
```
`install.sh` runs `graphify install --platform opencode` automatically after installing Graphify.

## Notes
- Code extraction is local (tree-sitter). Semantic passes over docs/media may use configured model backends; prefer `--code-only` for local-only code graphs.
- Do not commit generated graph outputs unless intended.
- Use alongside CodeGraph: CodeGraph for precise symbol/caller/callee/indexed code navigation; Graphify for corpus-level knowledge-graph/reporting.
