# Review instructions

Use for every change before merge (`/code-review`, or any review pass). Tag each
finding with its pass.

## Passes

- **Bugs**: logic errors, broken edge cases, and the paths where this repo's bugs
  can land: the paho background thread and the cache lock (a tool holding the lock,
  or reading the dict while the thread writes it), reconnects and the stale flag,
  the cache bound and payload cut, and concurrent scans.
- **Read-only and the network**:
  - Is every tool still read-only and annotated `readOnlyHint=True`? Could a tool
    publish, or change the persistent subscription?
  - Does `scan_topics` still use its own connection?
  - Does a wildcard bind still fail, and does the installer still refuse a
    non-loopback bind without the firewall checks and `-SiteAddress` rules?
- **Client contract**: do tool names, arguments and result shapes (with their output
  schemas) stay as graccess-mcp's galaxy plugin and the aggregator expect? A change
  needs a CHANGELOG entry that says so.
- **Plan compliance**: the diff matches `docs/plans/gh-<n>-*.md` for the issue the PR
  closes: files, order, proof. Unplanned files changed, or "Proof" items not
  demonstrated, are Important.
- **Boundaries**: `bind.py` changed here and not in the other three repos, or
  `scripts/ServiceConflicts.ps1` changed here alone. A dependency no longer pinned
  exactly. A CLAUDE.md or README statement this change made false.

## What Important means

Important: would break behavior, let a tool write or a scan disturb the
subscription, weaken the bind or firewall checks, break the client contract without
saying so, or contradict the accepted plan. Everything else, including style and
naming, is a Nit.

## Cap the nits

At most five nits; summarize the rest as a count.

## Do not report

`.venv-mqtt/`, `.venv-verify/`, `logs/`, and decisions CLAUDE.md lists as settled.
