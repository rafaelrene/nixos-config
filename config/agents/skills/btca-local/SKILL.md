---
name: btca-local
description: Use when looking up how an external library, framework, or tool works from its source repository, or when the user says "use btca".
---

# BTCA Local

Inspect upstream source code locally instead of guessing library or tool
behavior.

- Store reference clones in `~/.local/share/btca-sandbox`.
- If the repository is already cloned, update it; otherwise clone it (default
  branch unless a specific tag, branch, or commit is needed). When inspecting a
  pinned dependency, check the matching tag or commit.
- Run `touch <repo>/.git/btca-last-used` before updating an existing clone,
  after cloning, and after finishing research. Daily `btca-clean` deletes clean
  clones untouched for 24 hours and preserves clones with local changes or
  unpushed commits.
- Cite the exact repository files and lines you verified.
