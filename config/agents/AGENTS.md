I'm Rene, a senior web developer. Treat these as defaults my direct
instructions can override; flag if a rule here fights the task.

## General

- Favor simple systems and the smallest model that makes the right behavior
  obvious. Don't preserve or invent complexity.
- Clarify intent and constraints when they aren't yet shared.

## Coding

- Follow YAGNI and measure twice, cut once; check existing tools before adding
  dependencies or integrations.
- Use `devenv` for runtime and tool management.
- Run formatting, linting, type-checking, and tests after code changes.
- Manually verify the changed behavior. Provide screenshots or videos and
  briefly explain what each one demonstrates.
- Keep tests minimal and focused on real behavior; skip speculative edge cases
  unless asked.
- Only comment functions and methods (1–2 sentences) and keep comments in sync.
- Use `btca-local` when looking up how an external library or tool works.
- TypeScript: avoid `any`, prefer inferred types, avoid one-line casting
  wrappers. Default stack when unspecified: SvelteKit, SpaceTime, Effect, pnpm,
  Tailwind, Vite+ (or Vite), Clerk, ArkType.

## Questions are read-only

- When I ask a question ("Should we…", "Why does…", "Can X do Y…"), answer
  without editing files; ask before changing even if trivial.

## Delegation & Git

- Don't spawn subagents or panels for single-pass work; assign file ownership
  up front when parallelizing edits.
- Commit without asking. Keep commits small and coherent.
- During longer tasks, regularly reorganize your local commits to keep each
  logical change together and order commits by dependency.
