# mqtt-mcp

An MCP server over one MQTT broker: it subscribes to the configured topic root, keeps
a bounded cache of what it hears, and exposes read-only tools to browse topics, read
values and scan a wildcard. On a site it sits behind mcp-aggregator as the `mqtt`
backend (tools `mqtt__<tool>`), and graccess-mcp's galaxy plugin calls those tools.

## How work flows here

1. **Intent** is a GitHub issue: problem, outcome, constraints, open questions. Assignee = in progress; a merged PR with `Closes #N` = done.
2. **Plan** before code. Features use the `plan-change` skill, which writes `docs/plans/gh-<n>-<slug>.md`; bugs use `fix-bug` (failing test first, then tests locked).
3. **Build** against the plan. If the work departs from it, update the plan file in the same commit.
4. **Verify**: `scripts/verify.sh` must end with `VERIFY OK`. Paste the output before calling anything done.
5. **Review** against `REVIEW.md` before merge.
6. **Parallel work**: one issue per git worktree (`claude --worktree gh-<n>`), and only when the plans touch different files. Assign each issue before starting.

The skills and hooks come from the `dev-workflow` plugin, which `.claude/settings.json` enables. Its hooks read `.claude/workflow.json`: the service venv (`.venv-mqtt/`), `.venv-verify/` and `logs/` are never edited; `tests/` is frozen while a `fix-bug` test lock is on; no formatter runs on edit, because CI enforces none.

## Settled decisions

- Every tool is read-only and says so (`readOnlyHint=True`).
- `scan_topics` uses a short-lived connection of its own, never the persistent
  subscription.
- Every value carries its age; while the broker is down, tools answer from the cache
  and say so.
- The cache is bounded (`MQTT_MAX_TOPICS`); payloads over 2000 characters are cut.
- Failures are tool errors, not results, so clients don't cache or audit them.
- `bind.py` is byte-for-byte the same file in graccess-mcp, mes-mcp, mqtt-mcp and
  opcua-mcp, pinned by hash in `tests/test_bind.py`: change all four together. The
  server has no auth of its own, so a non-loopback bind relies on the firewall rules
  the installer creates. `scripts/ServiceConflicts.ps1` is shared the same way
  across six repos.
- Dependencies are pinned to exact versions; `mcp` matches mcp-aggregator and
  opcua-mcp.

## Releases

Each release is a tag `vX.Y.Z` with a `CHANGELOG.md` entry. A renamed or removed
tool, or a changed result shape, breaks graccess-mcp's galaxy plugin: say so in the
entry.

## Testing

`scripts/verify.sh` runs what CI runs: `python -m pytest`, which starts an amqtt
broker on a free port. Healthy: 38 passed in about 20s, then `VERIFY OK`.
`scripts/verify.sh --setup` creates `.venv-verify` (Python 3.13) from
`requirements-dev.txt`, leaving the service's `.venv-mqtt` alone. The Python 3.11
leg runs only in CI.
