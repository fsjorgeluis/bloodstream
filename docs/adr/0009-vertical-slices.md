# ADR-0009 — Deliver in vertical slices (lego tower)

- **Status:** Accepted
- **Date:** 2026-12-30
- **Phase:** 0+
- **Related:** [ADR-0005](0005-validate-thesis-first.md), [ADR-0008](0008-hexagonal-architecture.md), [ROADMAP.md](../ROADMAP.md), [DESIGN.md §14](../DESIGN.md#14-delivery-model-vertical-slices)

## Context

The roadmap and phases are grouped by technology and layer: five separate technical spikes, then
an engine phase, then a shell phase, then features. That horizontal planning style has concrete
problems for this project:

- many PRs and tasks compile and pass unit tests but do not change anything a human can actually
  do; integration is discovered late, when the pieces finally meet;
- feedback on latency, frictions, and usability arrives at the end of a phase instead of while
  building;
- horizontal skeletons invite speculative ports, adapters, folders, and abstractions that are not
  needed until a real slice uses them;
- the Phase 0 gate demands all validation spikes before anyone can try the product, so the thesis
  is checked in isolation from the experience it is meant to enable.

The project is built part-time and needs to keep momentum with small, individually valuable
increments that can be stacked like lego bricks.

## Decision

Organize all delivery into **vertical slices**. A slice is the smallest end-to-end increment that
delivers one **human-verifiable capability** through every layer it needs (Swift shell ↔ JSON-RPC
↔ Blood use case ↔ adapter/storage) and leaves the product runnable on `main`.

1. **One slice = one capability.** Slices are listed in order in [ROADMAP.md](../ROADMAP.md) with
   IDs (`V0.1`, `V1.1`, …). Every slice has an outcome, a human demo checklist, the features or
   hypotheses it covers, and measurable exit evidence.
2. **No horizontal PRs.** Infrastructure, ports, adapters, packages, or folders are introduced only
   when a slice uses them. Do not create empty skeletons, speculative interfaces, or "foundation"
   PRs that do not change what a human can do. Pure refactors and bug fixes are allowed, but they
   must be labeled as such and keep every earlier slice demo working.
3. **Slice Definition of Done** — a slice is merged only when:
   - it works end-to-end through the real boundaries it touches (for Phase 0 engine-only
     hypotheses, a one-command runnable demo harness is the top of the slice);
   - its human demo checklist passes on `main`;
   - automated tests cover the new behavior (Blood unit/contract tests, Swift tests where
     applicable);
   - metrics for the affected NFRs are measured and recorded (`bench/results/` or phase report);
   - docs are updated: slice marked done in ROADMAP, feature statuses in FEATURES, ADRs for
     decisions;
   - every previously working slice still works (no regression).
4. **One PR per slice by default.** Keep slices small enough (target ≤ 2–3 days of part-time
   work) to land in a single reviewable PR. If a slice cannot land in one PR, do not merge
   independently non-functional pieces: restack or split by user-visible capability instead.
5. **Measure inside slices.** Performance and reliability numbers are collected while building
   each slice, not in a separate benchmark phase. A reusable harness in `bench/` grows only as
   slices need it; raw data stays in `.local/`. A full black-box baseline of other launchers is
   optional and not on the critical path.
6. **Architecture inside a slice.** ADR-0008 (hexagonal engine) and the other architecture rules
   still apply, but only the ring packages needed by the slice are created. Slices may add ports,
   adapters, tables, or RPC methods when the slice needs them.
7. **Phase 0 validation slices.** Validation slices are still disposable code in `.local/spikes/`, but
   they follow the same vertical rule: the first slice (`V0.1`) is a walking skeleton that a human
   can use to search and open real apps, and it produces the evidence for H1, H5, and ADR-0006 at
   once. Engine-only hypotheses (H3, H4) still ship a single runnable demo command that crosses
   the real integration being validated.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Horizontal layers/phases (spikes by library, then engine, then UI) | Produces many PRs that add no user-visible capability, delays integration feedback, and invites speculative scaffolding. |
| Big-bang MVP before any validation | High risk of redesign if Blood, `pkg/lua`, or provider CLIs do not behave as expected; late human feedback. |
| Feature-flag platform first, features later | Still horizontal; a platform nobody has exercised is not validated. |
| Keep isolated spikes but add a demo at the end | The end-to-end risk is discovered late; two separate efforts (spike code + product code) for the same capability. |

## Consequences

- **Positive:** every merged PR leaves something a human can try; integration bugs surface early;
  the roadmap doubles as a demo script and progress tracker; Phase 0 shrinks from 5–8 days of
  isolated spikes to 3–5 days with the first human-testable prototype in the first slice.
- **Negative:** slices require discipline to stay small; some slices touch several layers at once,
  which means reviewers look at more than one file area; a slice may force a small refactor of
  earlier code instead of pre-built generality.
- **Things to keep in mind:** hit the demo checklist before merging; do not create empty adapters
  or planned folders just because DESIGN.md lists them; record measurements with the slice;
  engine-only validation slices must still be runnable by a human in one command.

## Validation

- Every merged PR maps to a slice in ROADMAP.md (or is a labeled refactor/bugfix) and changes a
  human-verifiable behavior.
- At the end of Phase 0, the walking-skeleton slice `V0.1` can be launched by a human and passes
  its checklist, and the report contains H1–H5 verdicts from the slices.
- At any point, a fresh checkout can be built and the latest completed slice's demo can be
  followed successfully.
