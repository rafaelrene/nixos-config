---
name: diagnose
description: Use when explicitly asked to use diagnose, or when investigating intermittent failures, performance regressions, or bugs that remain unexplained after initial investigation. Skip routine bugs with a clear cause.
---

# Diagnose

Systematic workflow for hard bugs. Skip phases only when justified.

## 1. Build a fast, deterministic feedback loop

Before hypothesizing, build an agent-runnable pass/fail repro: failing test at
the right seam, HTTP/CLI script, headless browser check, trace replay, minimal
harness, property/fuzz loop, `git bisect run` harness, or differential check.

- Optimize the loop for speed, sharp assertions, and determinism (pin time,
  seed RNG, isolate state).
- For intermittent bugs, raise the reproduction rate (loop 100×, parallelize,
  add stress or timing pressure) until it triggers reliably.
- For performance regressions, establish a baseline measurement or profile
  before changing code.
- If you genuinely cannot build a loop, stop, list what you tried, and ask for
  environment access, a captured artifact, or permission to add temporary
  instrumentation. Do not guess without a loop.

## 2. Reproduce

Run the loop and confirm it triggers the exact symptom the user reported,
reproducibly, capturing the concrete failure output or timing baseline.

## 3. Hypothesize

Generate 3–5 ranked, falsifiable hypotheses before testing any of them. State
each as a concrete prediction ("If X causes it, changing Y will fix/worsen
it"). Share the ranked list with the user so they can re-rank or rule items
out; proceed if they are AFK.

## 4. Instrument & probe

Test one variable at a time against a specific prediction. Prefer a debugger or
REPL inspection over broad logging; when logging, place targeted probes at
boundaries and tag every debug log (e.g. `[DEBUG-a4f2]`) for clean removal.

## 5. Fix & lock down

If a real test seam exists (exercising the actual trigger pattern, not a
shallow mock), turn the repro into a failing test first, apply the fix, confirm
it passes, and re-run the full original repro. If no good seam exists, call out
that architectural gap.

## 6. Clean up

Confirm the original repro no longer triggers, tests pass, all `[DEBUG-...]`
probes and throwaway harnesses are removed, and state the confirmed root cause
in the commit or PR message.
