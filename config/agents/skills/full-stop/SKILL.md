---
name: full-stop
description: Use when asked to run the full stop workflow.
disable-model-invocation: false
---

# Full stop

Deliver the change end to end on a task branch and hand back a reviewed PR.

- Authorizes implementation, checks, commits, pushes, PR creation/updates,
  branch updates (with explicit-head `--force-with-lease`), and fixes for
  verified in-scope review or CI issues.
- Do not merge, enable auto-merge, or enter a merge queue unless explicitly
  asked to merge; disable auto-merge if on. Never push to the default branch or
  bypass protection. Draft PR replies for approval before posting or resolving.
  Deployment, activation, and unrelated work need separate approval.
- Use [modernize](../modernize/SKILL.md) if the branch needs updating.
- Make the smallest change that meets the goal, prove it with tests or direct
  reproductions, then run [review-changes](../review-changes/SKILL.md) and fix
  verified in-scope findings (re-run proof and council after behavior changes).
- Commit, push, and open/update a non-draft PR with problem, proof, and council
  table; link it.
- Watch checks and review threads (in T3, parent calls `watch_pull_request` and
  unwatches before questions or handoff). Fix verified defects and separate CI
  infra failures.
- Recheck live head, checks, approvals, mergeability, and auto-merge before
  reporting `READY TO MERGE`, `WAITING FOR USER`, or `BLOCKED` with PR link,
  head SHA, proof, review outcome, risks, and remaining actions.
