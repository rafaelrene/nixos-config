---
name: create-skill
description: Use when the user wants to create or add a new skill to the workstation’s shared agent configuration.
disable-model-invocation: true
---

# Create a skill

Shared skills live under `<checkout>/config/agents/skills/<name>/SKILL.md` and
are auto-discovered across agents by Nix. If working in a worktree, edit that
checkout.

| Host | `<checkout>` |
| --- | --- |
| Othinus (NixOS) | `/data/code/nixos-config` |
| Proserpina (macOS) | `/Users/rafael/code/.personal/nixos-config` |
| Nephtys (macOS) | `/Users/raf/code/.personal/nixos-config` |

## Guidelines

- If the user provides complete skill content, preserve it verbatim and only
  flag broken frontmatter, references, or missing fields.
- Otherwise clarify behavior, boundaries, and trigger conditions, then draft a
  compact, self-contained `SKILL.md`. Add scripts, references, or templates in
  the skill directory only when they clearly improve reliability.
- Frontmatter: lowercase kebab-case `name` (<64 chars, matching directory),
  concise routing-only `description` (when to load it, not its steps), and
  explicit `disable-model-invocation` (`true` for manual-only, `false` for
  automatic).
- Never overwrite an existing skill directory without permission. Preview the
  proposed skill and get approval before creating files.
- After writing, run the repo formatter and relevant lint/validation checks.
  Don't commit, push, or activate without permission. Tell the user to run
  `ns <checkout>` to distribute a new skill (edits to existing skills take
  effect once agents reload).
