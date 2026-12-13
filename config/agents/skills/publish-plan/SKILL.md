---
name: publish-plan
description: Use when planning is complete and the model is about to recap, publish, revise, or republish an agreed plan. Do not use while material decisions or unresolved questions remain.
---

# Publish or revise a plan

Publish an agreed plan as a self-contained HTML file via `@rraf/pp` and return
its link.

- Use once decisions are settled (or when explicitly asked to publish a summary
  or doc). Preserve agreed decisions and scope without inventing new ones.
- Design the page with `frontend-design` and `modern-web-guidance` as a single
  self-contained HTML file in `mktemp -d` (inline CSS/JS, no external assets).
  Choose the clearest structure for the content; keep revisions visually
  consistent with prior versions.
- Include a compact top metadata bar (~30px) showing current version (`vN`),
  links to previous immutable snapshots, and created/updated timestamps.
- Explain clearly ("explain like I'm 5") with helpful visualizations, diagrams,
  and concrete examples, while staying exact on files, commands, and behaviors.
  Use interactive `localStorage`-backed checkboxes only for manual/external user
  actions (not agent checks).
- Run `@rraf/pp` through a temporary Nix shell:

```sh
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp "<abs-path.html>"
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp "<abs-path.html>" --draft "<draft-id>"
nix shell nixpkgs#nodejs_24 --command npx @rraf/pp list --json
```

- On revisions (`v2+`), check the current version (`x-pp-draft-version` or
  `list --json`), increment it, keep `Created At` and append-only newest-first
  change notes linking `vN-1` to its snapshot, and republish with `--draft`.
- Verify the rendered HTML (desktop and narrow viewport if preview is
  available), retry `pp` once on failure, and return the clickable link on
  success (keep the temp file and report the error and path on failure).
