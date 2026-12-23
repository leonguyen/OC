# Skill: CodeGraph (code intelligence / MCP)

## When to use
- You need to understand how code works, find where something is defined/used, trace callers/callees, or assess change impact.
- You want one high-signal context pack instead of many grep/read rounds.
- The repo is (or can be) indexed by CodeGraph (`.codegraph/`).

## Install
```bash
# CLI (Node/npm available)
npm install -g @colbymchenry/codegraph
codegraph --version
```
Or use the official installer from https://github.com/colbymchenry/codegraph.

## Wire into an agent (MCP + instructions)
```bash
# non-interactive, OpenCode global
codegraph install --target opencode --location global --yes

# other targets: claude-code, cursor, codex, gemini, etc. (see --help)
codegraph install --help
```
Restart the agent after install.

## Index a project (per project, user's decision)
```bash
cd /path/to/project
codegraph init        # builds .codegraph/ index (auto-syncs after)
codegraph status
```

## Use
```bash
# best first move: explore symbol/file/question
codegraph explore "AuthService login session validation"

# targeted lookups
codegraph callers <symbol>
codegraph callees <symbol>
codegraph node <symbol-or-file>
codegraph context "fix login redirect bug"
```

MCP (OpenCode): tool is exposed as `codegraph_codegraph_explore` (server-key-prefixed). Pass `projectPath` when querying a repo that has `.codegraph/`.

## Notes
- If there is no `.codegraph/`, do not index silently; ask/use normal Read/Grep/Glob.
- Re-index after upgrades if answers seem stale: `codegraph index`.
- Indexes are local; do not commit `.codegraph/` unless intentionally desired.
