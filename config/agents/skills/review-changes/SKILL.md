---
name: review-changes
description: Use when asked to review changes.
disable-model-invocation: false
---

# Review changes

Stay read-only (tests and temporary reproductions are allowed; clean up
artifacts afterward). Prioritize bugs, useful improvements, then guide
violations.

- Accept a PR, branch, commit range, or worktree (default: current changes,
  including relevant staged/unstaged/untracked files). Prefer T3 tools, then
  the host CLI (`gh`, `bkt`/`acli`/`twg`, or `fj`).
- Use [council](../council/SKILL.md) in read-only mode (reviewers do not edit
  or delegate) and review the diff yourself. Verify every delegate finding
  before reporting it.
- Report only real issues introduced, exposed, or worsened by the change,
  verified via tests, reproductions, or complete code traces through callers,
  types, and safeguards. Reject hypotheticals.
- Track finding IDs across rounds; later rounds check fixes and open findings.
  Skip extra council rounds for formatting or trivial verified edits. Show
  unresolved reviewer disagreements instead of averaging them away.
- Leave code fixes and PR description edits to the author or calling workflow.
- Report verdict (`APPROVED`, `CHANGES NEEDED`, or `UNRESOLVED`) with base/head,
  findings ranked `P0`–`P3`, checks run, coverage limits, and the council score
  table. Explain each finding simply ("explain like I'm 5") with clear
  explanations, concrete examples, location, root cause, verification, minimal
  fix (citing the rule for guide violations), and visualizations when helpful.
