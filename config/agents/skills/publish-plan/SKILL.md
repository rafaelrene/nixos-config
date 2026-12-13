---
name: publish-plan
description: Use when planning is complete and the model is about to recap, publish, revise, or republish an agreed plan. Do not use while material decisions or unresolved questions remain.
---

# Publish or revise a plan

Turn an agreed plan into a self-contained HTML document built from
[`template.html`](template.html), publish it with `@rraf/pp`, and return its
link.

## When to run

- Default: use only after planning is settled for one coherent, PR-sized effort
  with no unresolved decisions. If material questions remain, return to
  planning instead of publishing vague placeholders.
- If the user explicitly asks to publish a summary or broader document, follow
  their request.
- Preserve agreed decisions, scope, constraints, and verification without
  inventing new decisions or reopening settled ones.

## Commands

Always run `@rraf/pp` through a temporary Nix shell:

```sh
# Initial publication (v1)
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp "<abs-path.html>"

# Revision (v2+) — always target the same draft
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp "<abs-path.html>" --draft "<draft-id>"

# Inspect existing drafts/versions
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp list --json
```

## Revisions (v2+)

1. Identify the prior URL and draft ID (ask if unclear).
2. Read the published doc and confirm its current `pp` version via
   `x-pp-draft-version` or `list --json`. Stop and ask if metadata and `pp`
   disagree.
3. Preserve the plan ID, `Created At`, and existing append-only history (never
   edit older entries). Set version to `current + 1` and update `Updated At` to
   the current local timestamp.
4. Prepend a newest-first history entry (`vN-1 → vN`, with `vN-1` linked to its
   immutable `pp` snapshot), timestamp, concrete changes, and agreed rationale.
   For legacy drafts predating history tracking (version > 1), add one
   collapsed entry (`Versions 2-N: History unavailable because this plan
   predates revision tracking.`) before normal entries.

## Structure & content

Required section order:
1. Why this change
2. Desired outcome
3. Implementation plan
4. Verification
5. Change history *(v2+ only; omit on v1 and number After launch as 05)*
6. After launch *(always last; if none, write `No follow-up recommendations or improvements at this time.`)*

- **Metadata:** show `vN`, `Created At`, and `Updated At` in local timezone
  with ISO values in `<time>` elements (matching on v1). Generate a stable plan
  ID from project, topic, and creation date so checkbox state survives updates.
- **Specificity:** name exact files, symbols, commands, and observable results.
  Include copy-ready code when localized and settled; label illustrative
  pseudo-code/diffs. Mark intentionally flexible details as **Implementation
  discretion** with boundaries.
- **Checkboxes:** use interactive checkboxes (`data-check-id`, unique and
  semantic) only for manual or external actions/verification. Keep
  agent-runnable checks as plain text. If there are no manual actions, remove
  the manual-check markup so progress controls stay hidden.

## Build, verify, and publish

1. Copy [`template.html`](template.html) into `mktemp -d` with a descriptive
   `.html` filename. Build revisions from the current template, keeping its
   visual system and `localStorage` JS intact.
2. Replace all markers, remove instructional comments and unused blocks, escape
   HTML properly, and keep everything self-contained (inline CSS/JS, system
   fonts, no external assets).
3. Verify structure, metadata, unique `data-check-id`s, no leftover markers, no
   external assets, and inspect desktop + narrow layouts in browser preview if
   available (otherwise run deterministic checks).
4. Publish via the Nix shell command above; retry once on failure and verify
   the returned draft ID and version match.
5. On success, return the clickable published link without duplicating the full
   plan in chat. On failure or mismatch, keep the temporary HTML file and report
   the error, cause, next steps, and absolute local path.
