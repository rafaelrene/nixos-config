---
name: modernize
description: Use when asked to modernize a PR or branch.
disable-model-invocation: false
---

# Modernize

Check whether a stale branch or PR still makes sense before updating it.

- Inspect diff, PR context, remotes, target branch, and submodules (prefer T3
  tools, then `gh`, `bkt`/`acli`/`twg`, or `fj`). Check newer target commits
  for replacements or changed contracts.
- Choose `MODERNIZE` (still fits), `REWORK` (propose smallest rewrite; wait for
  approval), or `CLOSE` (explain why obsolete; recommend closing, don't close).
- Commit or push only when authorized (including via `full-stop`). Resolve
  conflicts against current intent, verify rebases with `git range-diff`, keep
  submodules aligned, and run checks.
- Verify no new remote commits before pushing with
  `--force-with-lease=<branch>:<observed-sha>`. Never merge, close, deploy, or
  activate; recheck and link the PR after pushing.
