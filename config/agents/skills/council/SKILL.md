---
name: council
description: Trigger this if the user says 'council'.
---

# Council

Run a three-model panel for code review, design/prototype critique, or feedback.

- Fix known issues and run checks before a code audit unless the user is
  replacing the implementation.
- Use the latest flagship model from Codex, Claude, and Antigravity at high
  reasoning effort (or user-named models). In T3 Code, resolve via
  `orchestrator_capabilities` and run in parallel with `delegate_task`. Report
  unavailable models instead of substituting.
- Keep review delegates read-only and ask each for a score out of 10. Push back
  on speculative edge cases and scope creep; favor simplicity.
- When iterating on your own code or designs, apply agreed improvements and
  re-run until delegates meet the target (skip rounds for trivial verified
  edits).
- Put the score table (`Rounds: N`, columns `Delegate | Round 1 | ...`, `no
  score` if omitted) in the PR description when you own/update an open PR
  (never a comment); otherwise put it in the reply.
