# ROADMAP — Bloodstream

> Last updated: 2027-01-01 · Status: draft v0.2 (vertical-slice delivery)
> Related docs: [FEATURES.md](FEATURES.md) · [DESIGN.md](DESIGN.md) · [adr/](adr/README.md)

## Vision

A **local-first, lightweight, and fast** launcher for macOS: a **Swift** shell for everything that
touches macOS, a **Blood** engine for logic, indexing, search, and the extension runtime, **Lua**
extensions, and **optional AI provided by the user** (OpenCode, Claude, Gemini, or any other tool
they already use). No subscription, no accounts, no telemetry.

## How to read this roadmap

- Work is organized into **vertical slices** (ADR-0009): each slice is the smallest end-to-end
  increment that delivers one **human-verifiable capability** and leaves the product runnable.
  There are no horizontal "layer first" PRs.
- Slices are grouped into phases. Every slice has an ID (`V0.1`, `V1.1`, …), a human demo, the
  features/hypotheses it covers, and measurable exit evidence.
- Slice status: `[ ]` pending · `[~]` in progress · `[x]` done.
- Phase status follows its slices: `[ ]` pending · `[~]` in progress · `[x]` done.
- Feature detail (priority, phase, status) lives in [FEATURES.md](FEATURES.md).
- Architecture decisions are recorded as ADRs in [adr/](adr/README.md).
- Numeric performance targets are **provisional** until measured on the same machine during the
  first slices (see NFRs in FEATURES.md).

### Definition of Done for a slice (ADR-0009)

1. Works end-to-end through every real boundary it touches. For Phase 0 engine-only hypotheses, a
   one-command runnable demo harness is the top of the slice.
2. Its human demo checklist passes on `main`.
3. Automated tests cover the new behavior (Blood unit/contract tests, Swift tests where relevant).
4. Metrics for affected NFRs are measured and recorded (`bench/results/` or phase report).
5. Docs are updated: slice checked in this roadmap, feature statuses in FEATURES, ADR for decisions.
6. Every earlier slice still works.
7. One PR per slice by default; slices target ≤ 2–3 days of part-time work. Never split a slice
   into independently merged PRs that add no functionality on their own.

## Hypotheses to validate in Phase 0

| ID | Hypothesis | How it is tested | Approval criterion | Fallback if it fails |
|----|------------|------------------|--------------------|----------------------|
| **H1** | Blood is suitable for the engine (IPC, SQLite, fuzzy search, indexing, concurrency) with enough stability for daily use. | Slice V0.1: Blood sidecar with JSON-RPC, `bsqlite`, `pkg/fuzzy`; 1 h continuous use. | 0 crashes in 1 h of continuous use; `blood test` green; no RPC loop stalls. | Engine in Swift behind the same JSON-RPC interface; Blood stays for CLI/AI pieces. |
| **H2** | Blood can talk to macOS when the engine needs it (`pkg/objc` / FFI: FSEvents, notifications, system APIs). | Default: keep macOS integration in Swift and the engine portable (ADR-0001). Optional smoke check: call a real ObjC API / receive `pkg/watch` Darwin events from Blood. | V0.1 ships with all macOS integration in Swift and zero FFI in the engine (accepted fallback), or the smoke check works without memory corruption. | All macOS integration lives in Swift; the Blood engine stays 100% portable (no FFI). |
| **H3** | `pkg/lua` works as the extension runtime: host functions, permissions, limits, negligible latency. | Slice V0.2: embedded VM, host functions, permissions, step/time limits, 3 fixture scripts. | Typical script ≤ 5 ms p95; host can deny capabilities; an infinite-loop script is cut without bringing down the engine. | Restrict the API to the subset that works; contribute fixes to `pkg/lua`; last resort: C liblua behind FFI with the same interface. |
| **H4** | AI features can be delivered through **user-provided providers** (OpenCode, Claude, Gemini, or a custom command), are **optional**, and require no cost, account, or credentials managed by Bloodstream. | Slice V0.3: invoke at least two locally available provider CLIs from Blood with streaming, model selection, cancellation, timeout; verify the no-provider state. | Streaming response visible and cancellable; ≥ 2 provider adapters working; app fully usable without any provider; 0 credentials stored by Bloodstream. | Generic command-template adapter only; hide AI commands when no provider is configured. **Accepted fallback decision (2026-12-31):** OpenCode ACP live-verified against v2.6.7 + generic command-template adapter fixture-verified; second real provider deferred to Phase 4. This supersedes the generic-command-template-only fallback for Phase 0 closure. |
| **H5** | The hybrid Swift ↔ Blood architecture over JSON-RPC is imperceptible and reliable. | Slice V0.1: RPC round-trip and keypress→result latency; engine restart test. | Round-trip ≤ 2 ms p95; engine restart without losing history or settings. | Move hot paths to Swift or embed Blood as a C-ABI library (reopen ADR-0001). |

**Phase 0 exit gate:** slices V0.1–V0.3 done, all five hypotheses approved (or with an accepted,
documented fallback), the report `docs/spikes/poc-report.md` published with verdicts and the
machine/versions used, measurements collected in the slices, and ADR-0006 accepted. H2 is
normally satisfied by adopting its documented fallback (portable engine, macOS in Swift) in V0.1;
the optional FFI smoke check is not on the critical path.

---

## Phase overview

| Phase | Name | Estimate | Main gate |
|-------|------|----------|-----------|
| 0 | Validate the thesis with vertical slices | 3–5 days | V0.1 human-testable walking skeleton + V0.2/V0.3 proofs; H1–H5 approved or fallback; report + ADR-0006 |
| 1 | Launcher MVP (slices) | 1.5–2 weeks | Daily driver for launching apps; latency/memory NFRs met |
| 2 | Productivity (slices) | 1–2 weeks | Clipboard, snippets, quicklinks, actions, system commands stable |
| 3 | Lua extensions (slices) | 2–3 weeks | Notes + converter extensions sandboxed and working; SDK documented |
| 4 | AI with user-provided providers (optional, slices) | 1–2 weeks | Streaming chat and context with the user's own tool; works with no providers |
| 5 | File search and system (slices) | 2–3 weeks | 1M-name index at target latency |
| 6 | 1.0 and polish (slices) | 2+ weeks | Packaged, self-updatable app (ad-hoc); onboarding; QA gate |

Estimates are for one developer working part-time and are revised at the end of each phase.
Phase 0 was reduced from 5–8 days to 3–5 days because validation happens inside the same
end-to-end slices that produce the human-testable prototype (ADR-0009).

---

## Phase 0 — Validate the thesis with vertical slices `[x]`

**Objective:** retire the technical risks with the smallest end-to-end slices, starting with a
human-usable prototype, and close the panel UI decision. All code in this phase is **disposable**
and lives in `.local/spikes/`.

| Status | Slice | Outcome / human demo | Hypotheses & decisions | Evidence / exit criteria |
|--------|-------|----------------------|------------------------|--------------------------|
| `[x]` | **V0.1 Walking skeleton: search & open apps** | Minimal `Bloodstream.app` (ad-hoc signed) with global hotkey, non-activating `NSPanel`, text input with IME/accents, results list with icons, and Enter to open an app. It spawns a Blood engine over JSON-RPC/NDJSON; engine scans `/Applications`, `/System/Applications`, `~/Applications`, ranks with `pkg/fuzzy`, answers `system.hello`/`system.ping`/`query`/`action.run`, persists minimal usage in `bsqlite`, and restarts on kill. | H1, H5; decides ADR-0006; calibrates RNF-01…RNF-05, RNF-12 | Human demo checklist passes on all Spaces/monitors; RPC round-trip ≤ 2 ms p95; hotkey→visible ≤ 50 ms p95; keypress→results ≤ 16 ms p95 on the real app set; 0 crashes in 1 h of scripted continuous queries; kill/restart keeps state; numbers recorded with machine/versions; ADR-0006 updated. Complete: implementation, tests, release measurements, soak, persistence verification, ADR-0006, and the full human checklist (including VoiceOver and second monitor) passed as recorded below. |
| `[x]` | **V0.2 Lua host proof** | One-command runnable demo in `.local/spikes/` that loads fixture Lua scripts in `pkg/lua`, calls 2–3 host functions, denies access without permission, and cuts an infinite loop while the host stays alive. | H3 | Typical script ≤ 5 ms p95; permission denial demonstrated; infinite loop cut; supported subset documented (coroutines, `pcall`, metatables, string patterns); `blood test` green. Complete: warm `hello` p95 `0.812 ms`, `patterns` p95 `0.038 ms` (N=500); infinite cut max `1.589 ms` (N=20); 2,000-run stress final RSS `15.94 MiB`; Blood `61` tests and Swift `11` tests green; human checklist passed (follow-up fixes: fuzzy precision floor and Tab→results Enter activation); evidence in `bench/results/2026-12-31-v0-2-lua-host.md` and `poc-report.md`. |
| `[x]` | **V0.3 AI bridge proof** | One-command runnable demo in `.local/spikes/` that invokes two provider CLIs available on the machine (e.g. OpenCode and Gemini) with streaming, cancellation, timeout, model selection where exposed, plus a clean "no provider configured" state. **Completion note (2026-12-31):** engine/RPC demo `demo_v0_3.sh` passed 7/7 checks using OpenCode v2.6.7 live + the command-template fixture CLI; the second real AI provider criterion is waived under the accepted H4 fallback decision and deferred to Phase 4; no Swift panel UI in this engine-only slice. | H4 (accepted fallback) | ≥ 2 providers streaming and cancellable; timeout kills the request; no credentials stored or logged; exact CLI contracts and tested versions documented; works with no provider configured. **Completion note (2026-12-31):** OpenCode ACP live-verified; generic command-template adapter fixture-verified; timeout/cancel/cleanup/no-provider/privacy verified; second real AI provider not live-verified (accepted H4 fallback decision, deferred to Phase 4). |

**V0.1 human demo checklist** (the first thing a human can try):
- Start the app and open the panel with the global hotkey.
- Panel appears above full-screen apps, on another Space, and on a second monitor without stealing
  focus from the active app.
- Type with accents/emoji; search "term" and see ranked results with real app icons.
- Navigate with arrows and open Terminal with Enter; Esc closes the panel.
- Kill the engine process; the shell restarts it and state persists.
- Works with no network, no AI provider configured, and no extensions installed.

**Scope notes:**
- **H1, H5 and ADR-0006 are validated together in V0.1**; there is no separate benchmark spike.
  Build the minimal `bench/` measurement needed for V0.1 and record aggregates in
  `bench/results/`. A black-box baseline of existing launchers is optional; if measured, raw data
  stays in `.local/` and only method + aggregates go in the report.
- **H2:** default to the accepted fallback (macOS in Swift, engine 100% portable). Only run the
  optional `pkg/objc`/`pkg/watch` smoke check if a later slice wants FSEvents in the engine.
- `pkg/ui` is not prototyped unless V0.1 fails the panel criteria with AppKit; ADR-0006 starts
  from the Swift/AppKit bias documented there.
- Reusable harness code belongs in `bench/`; all other Phase 0 code is disposable in `.local/spikes/`.

**V0.1 closing note (2026-12-30/31):** Complete. Implementation lives in
`.local/spikes/v0.1-walking-skeleton/` with the reusable RPC harness in `bench/`. Release evidence
is recorded in `bench/results/2026-12-30-v0-1-walking-skeleton.md` and
`docs/spikes/poc-report.md`: all automated latency/resource thresholds passed (RPC p95
0.038 ms, panel show p95 8.62 ms, text-change→results p95 12.03 ms, first frame 130.69 ms,
idle shell+engine 58.31 MiB / 0.000% CPU), the 1 h engine RPC soak completed with 0 crashes
/ 0 protocol errors / 0 stalls (269,440 requests), the 1 h app benchmark-mode soak
completed with 0 failures (15,115 show/text cycles), persistence survived `kill -9` with
`0700`/`0600` permissions, and ADR-0006 moved to Accepted (Option A: Swift/AppKit). The
human demo checklist passed completely, including `⌥Space`, focus return, Esc/outside
click, accents/emoji/`⌘V`, no-results, ranked results/arrows/Enter, full-screen/Spaces/
second monitor, VoiceOver, and Quit. V0.3 was still pending at that point.

**V0.2 closing note (2026-12-31):** Complete. Implementation lives in the extended V0.1 spike
(`.local/spikes/v0.1-walking-skeleton/`) plus fixtures/scripts/README in
`.local/spikes/v0.2-lua-host/`, with the reusable harness in `bench/v0_2_lua_bench.swift`. H3
passed: warm `hello` p95 `0.812 ms` and `patterns` p95 `0.038 ms` (N=500), infinite-loop cut max
`1.589 ms` (N=20), permission/sandbox checks passed, bounded VM residency stress kept RSS bounded
(final `15.94 MiB`) over 2,000 mixed runs, and per-extension SQLite storage survived `kill -9`.
Blood `61` tests, Swift `11` tests, `smoke_rpc.sh`, `demo_rpc_v0_2.sh`, `verify_state.sh`, and
`demo_v0_2.sh --no-open` passed; V0.1 regression targets stayed green. The interactive human
demo checklist passed (including VoiceOver and V0.1 search/open); two observations were fixed
afterward (sparse fuzzy app matches like `cam` → `Navicat Premium Lite` suppressed by a score
floor for 3+ char queries; `Enter` now activates the selected row when focus is in the results
table after `Tab`). Q2 is resolved (synchronous host functions, `loading` + later-event async
model, deterministic limits + host-call deadline checks, no coroutines). Evidence:
`bench/results/2026-12-31-v0-2-lua-host.md` and `docs/spikes/poc-report.md`. V0.3 was still
pending at that point for the Phase 0 exit gate.

**V0.3 closing note (2026-12-31):** Complete via the accepted H4 fallback decision (2026-12-31): OpenCode ACP live-verified against v2.6.7 + generic command-template adapter fixture-verified; second real provider deferred to Phase 4. Engine-side AI
bridge implemented in the extended V0.1 spike (`.local/spikes/v0.1-walking-skeleton/engine/`)
plus local assets under `.local/spikes/v0.3-ai-bridge/`: optional read-only
`ai.json`/`BLOODSTREAM_AI_CONFIG` provider configuration, provider discovery/selection, model
listing/selection, OpenCode ACP adapter (live-verified OpenCode v2.6.7), generic command-template
adapter (fixture-verified), `ai.providers.list` / `ai.ask` / `ai.cancel` RPC with streaming
notifications and error codes, concurrent asks, cancellation, configurable timeout with
process-group cleanup, EOF/shutdown cancellation, and a clean zero-provider state. The
one-command engine/RPC human demo checklist (`scripts/demo_v0_3.sh`) passed all 7 checks:
zero-provider state, configured provider listing, visible streaming with model selection,
cancellation, model rejection, timeout, and live OpenCode check. Blood `125` tests passed / `0`
failed (three consecutive full-suite runs after stabilizing PID-fixture tests);
`verify_v0_3.sh`, `smoke_rpc.sh`, and `demo_rpc_v0_2.sh` passed. H4 was accepted via its
explicit fallback decision (OpenCode is the only real provider live-verified; command-template is
fixture-verified; second real provider deferred to Phase 4); V0.3 has no Swift panel UI and
second provider/settings/history/context/MCP/`ai.ask` Lua host function remain deferred to
Phase 4. Evidence: `docs/spikes/poc-report.md`, `.local/spikes/v0.3-ai-bridge/README.md`.

**Deliverables:** `.local/spikes/` code for V0.1–V0.3, minimal reusable harness in `bench/`,
`docs/spikes/poc-report.md`, ADR-0006 decided, ROADMAP/FEATURES updated with findings and revised
estimates.

**Exit criteria:** V0.1–V0.3 done with their demo checklists passing; H1–H5 approved or accepted
with a fallback; report published with a hypothesis → measurement → verdict table, machine, and
versions; Phase 1–4 estimates revised with real data.

**Phase 0 closing note (2026-12-31):** Complete. V0.1–V0.3 done with human demo checklists
passing (V0.3 via the accepted H4 fallback decision recorded in the H4 row and ADR-0003
Validation); H1, H3, and H5 pass; H2 portable-engine fallback accepted; H4 accepted fallback
explicitly recorded (OpenCode live + command-template fixture; second real provider deferred);
the report is published in
`docs/spikes/poc-report.md` with machine/versions/evidence; ADR-0006 is accepted. Phase 1–4
estimates were reviewed against Phase 0 results and left unchanged. Phase 0 spike code remains
local-only under `.local/spikes/`; Phase 1 starts by promoting the engine into `engine/` and the
shell into `apps/macos/`.

---

## Phase 1 — Launcher MVP `[~]`

**Objective:** an app launcher you can use every day, built slice by slice. The app is usable for
launching apps after V1.1 and gains one capability per slice.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[x]` | **V1.1 Search & launch apps (product)** | Promote the walking skeleton to `apps/macos/` and the minimal hexagonal `engine/`: app index of the three Applications dirs, fuzzy ranking, launch/activate existing instance, icons via `NSWorkspace`, panel across Spaces/monitors, full IME, keyboard navigation, engine supervision, ad-hoc signed `.app`. | L-02, L-03, L-04; RNF-01…RNF-05, RNF-12 | Release-build NFRs met on the fixed machine; Blood + Swift + RPC contract tests green; human demo finds and opens apps; README dev instructions. |
| `[x]` | **V1.2 Calculator** | Typing an arithmetic expression shows the result in the panel; Enter copies it; invalid input shows a clean error. | L-11 | Own parser in Blood (no `eval`), unit/property tests; expressions, parentheses, `%`, functions, Spanish/English phrases, error handling, and copy demo passed 2027-01-01. Numeric scalar results only; symbolic calculus and graphing remain possible future enhancements if graphing becomes a product goal. |
| `[x]` | **V1.3 Settings, hotkey & launch at login** | Accessible Settings window; configurable global shortcut; live appearance/accent/transparency; guided Spotlight handoff; actual login item state. Shell preferences persist across restarts. | L-01, S-01, S-02, S-06 | Implementation, user-reported manual demo, and local UI E2E complete. `ui-settings` passed 8/8 and `ui-panel` passed 30/30, including isolation and cleanup checks. Release measurements are recorded in `bench/results/2027-01-02-settings.md`. |
| `[ ]` | **V1.4 Built-in commands** | Built-in commands searchable in the panel: open settings, restart engine, reveal selected app in Finder, quit app. | L-05 | Demo each command from the panel; failure paths show an error/toast. |
| `[ ]` | **V1.5 Usage-aware ranking** | Frequently and recently used apps/commands rise in results; usage survives engine and app restarts. | L-06 | Demo ordering changes after use; `bsqlite` persistence and ranker policy tests. |

**V1.1 closing note (2027-01-01):** Product implementation, automated verification, and release measurements complete; the human demo checklist (task 6.1) and visual/accessibility sign-off (task 6.2, including VoiceOver, Spaces/second monitor, appearance and Reduce Motion/Transparency checks) passed on 2027-01-01. Slice marked `[x]`.

**V1.2 closing note (2027-01-01):** Numeric calculator implementation and automated verification complete; the user-tested demo passed for expressions, functions, power, Spanish aliases, errors, and Enter-to-copy. Symbolic calculus and graphing remain possible future enhancements if graphing becomes a product goal. Slice marked `[x]`.

**V1.3 closing note (2027-01-02):** Settings, shortcut, Spotlight handoff and login controls passed the user-reported manual demo. Local UI E2E passed (`ui-settings` 8/8; `ui-panel` 30/30), and release performance/resource measurements are recorded in `bench/results/2027-01-02-settings.md`. Slice marked `[x]`.
`engine/` is the single hexagonal Blood package (`bloodstream_engine`, toolchain `0.0.30`,
`2026.1231.0-beta.0`) with app-only `system.hello`/`system.ping`/`query`/`action.run`, product
SQLite schema `1` (`meta` + `usage`, `0700`/`0600`, newer-schema rejection), and RPC contract
fixtures; `blood check`/`blood test` passed 51/51. `apps/macos/` is the SwiftPM product shell with
engine supervision/restart, app-only panel, and the `docs/UI_DESIGN.md` "pulse / stream" token
foundation; `swift build -c release`/`swift test` passed 21/21. `scripts/build_run.sh --no-open`
produced signed `dist/Bloodstream.app` (6012 KiB ≤ 20 MB with app icon, `codesign --verify --deep --strict`
valid, `com.bloodstream.app`), `scripts/smoke_rpc.sh`, `scripts/verify_state.sh`, and
`scripts/engine_contract_test.sh` passed. Release measurements: engine ready `36.75 ms`;
`system.ping` p95 `0.036 ms` (p50 `0.023`/p99 `0.051`); burst `64/64` correlated; panel show p95
`7.76 ms`; text→results p95 `13.49 ms`; first frame `131.97 ms`; idle shell+engine
`63.69 MiB / 0.030% CPU`; 600 s engine RPC soak `0 crashes / 0 protocol errors / 0 stalls`
(46,472 requests; default 1 h soak configurable, full-hour run not completed this session). Evidence:
`bench/results/2026-12-31-v1-1-search-launch-apps.md`. Automated checks passed, and the
human demo checklist (build/launch, physical hotkey, full-screen/Spaces/second monitor, IME/
emoji/paste, ranked results/icons, keyboard open/activate, Esc/outside click/focus restore,
kill/restart persistence, offline/no-AI/no-extensions, clean quit) plus the visual/accessibility
sign-off (light/dark, Reduce Transparency/Motion, all states, scrolling, signature marks,
VoiceOver, contrast) passed on 2027-01-01.

**Exit criteria:** slices V1.1–V1.5 done; the app replaces the user's launcher for launching apps
for 1 week without crashes; release-build latency, startup, and memory NFRs met.

---

## Phase 2 — Productivity `[ ]`

**Objective:** the rest of the core daily-driver features, one usable capability per slice.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V2.1 Clipboard history (safe core)** | Swift clipboard watcher discards concealed/transient/auto-generated items; text/link history persisted in SQLite; search in panel; paste, copy, delete, pin; pause capture and configurable retention. | C-02, C-04, C-09 | Demo copy/search/paste/delete; excluded types never stored; restart keeps history; delete-all removes DB and blobs; filtering tests. |
| `[ ]` | **V2.2 Clipboard images & type filters** | Images stored as hash blobs; filters for text, link, image, color. | C-01 (images), C-03 | Demo image copy/paste and filters; blob files `0600`; retention applies to blobs. |
| `[ ]` | **V2.3 Snippets** | Create snippets with keyword/hotkey and insert into the active app; placeholders `{clipboard}`, `{date}`, `{uuid}`. | C-05, C-07 | Demo insertion into another app; Accessibility degradation explained; placeholder tests. |
| `[ ]` | **V2.4 Quicklinks** | URL templates with placeholders open in the browser. | C-06 | Demo quicklink with placeholders; unit tests. |
| `[ ]` | **V2.5 Action panel & aliases** | `⌘K` action panel on results (open, reveal, copy path, etc.) plus aliases/keywords per command. | L-07, L-08 | Demo actions on apps, commands, and other results; aliases resolve in search; tests. |
| `[ ]` | **V2.6 System actions** | Sleep, lock screen, empty trash, restart/shut down as commands, with confirmation for destructive actions. | S-07 | Demo each action; destructive actions require confirmation. |
| `[ ]` | **V2.7 Favorites & search history** | Pin favorites and browse recent searches in the panel; persisted locally and deletable. | L-13 | Demo pinning and history; persistence and delete tests. |

**Exit criteria:** slices V2.1–V2.7 done; clipboard holds ≥ 1 week of history without corruption
or sensitive entries; snippets, quicklinks, and actions usable from the panel; clipboard filtering
tests in place.

---

## Phase 3 — Lua extensions `[ ]`

**Objective:** an own, sandboxed, lightweight extension system built on `pkg/lua`, grown from one
working extension to the full manager and SDK.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V3.1 First Lua extension end-to-end** | Load an extension folder (`manifest.json` + Lua) from a local directory; its command appears in search; returns a declarative list view with actions rendered in the panel; per-extension key-value storage. Demo: notes extension. | X-01, X-02 (list/actions), X-04, X-07 | Demo running the notes extension from the panel; manifest loading and storage isolation tests; extension failure returns error to UI. |
| `[ ]` | **V3.2 Full host API, permissions & limits** | Detail/form/toast views; explicit permission grants shown to the user; host functions enforce permissions; step/memory/time limits cut misbehaving scripts without killing the engine. | X-02 (complete), X-03; RNF-07, RNF-10 | Demo form-based converter with permission prompt; unpermitted-access and infinite-loop fixtures denied/cut; typical script ≤ 5 ms p95. |
| `[ ]` | **V3.3 Extension manager & hotkeys** | Manager to install from folder/zip, enable/disable/uninstall, review granted permissions; extension command keywords and optional hotkeys. | X-04 (keywords), X-05, X-06 | Demo install/enable/disable/remove and bind a hotkey; manager state persists. |
| `[ ]` | **V3.4 Extension HTTP allowlist** | `net.http` host function restricted to domains declared in the manifest; requests outside the allowlist fail. | X-08 | Demo allowed request vs blocked domain against a fixture server; tests for every mismatch. |
| `[ ]` | **V3.5 SDK, scaffold & examples** | `bloodstream new-ext` scaffold; extension development guide; notes and converter examples. The ask-AI example lands with V4.4 once `ai.ask` exists. | X-09, X-10 | Scaffold creates a runnable extension; 2 examples working; API docs with no open questions. |

**Exit criteria:** slices V3.1–V3.5 done; notes and converter extensions working (ask-AI example
completed in V4.4); isolation tests pass (access without permission denied, infinite loop cut);
API docs complete.

---

## Phase 4 — AI with user-provided providers (optional) `[ ]`

**Objective:** AI features that work with whatever AI tool the user already has — no subscription,
no credits, no accounts managed by Bloodstream. The app remains fully functional without AI.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V4.1 Ask AI with one provider** | Engine provider adapter layer (detection, streaming, cancellation, timeout), one built-in adapter + generic command-template adapter; "Ask AI" command streams into a response view with cancel/retry/copy; hidden or explained when no provider is configured. | A-01, A-08 (partial), A-09; H4 in product | Demo real streaming prompt + cancel with an installed provider; clean zero-provider state; no credentials stored/logged; fixture tests. |
| `[ ]` | **V4.2 All built-in providers & model selection** | Add Claude and Gemini adapters; list available models from the configured provider and select provider/model in the panel/settings. | A-03, A-08 (complete) | Fixture tests for every adapter (stream, error, timeout, cancel); manual check with ≥ 2 real providers; model list works where exposed. |
| `[ ]` | **V4.3 Context & local history** | Attach active selection, clipboard, or file paths with a preview of what will be sent; local deletable conversation history. | A-02, A-04 | Demo attaching selection/clipboard/path with preview; delete history; history persists locally and never syncs. |
| `[ ]` | **V4.4 `ai.ask` for extensions + ask-AI example** | Host function `ai.ask` under permission `ai.provider` with first-use confirmation; fails with `AI_NOT_CONFIGURED` when no provider; third example extension. | A-05, X-10 | Demo ask-AI extension with and without provider; permission denial test; prompt shown before sending. |
| `[ ]` | **V4.5 MCP client (optional)** | User-configured MCP servers expose tools to chat via `pkg/mcp`. | A-06 | Optional as time allows; demo with one configured MCP server. |
| `[ ]` | **V4.6 Semantic math via AI (optional)** | Open-ended/contextual natural-language calculations (multi-clause word problems, free-form tips/taxes/discounts phrasing, unsupported languages) delegated to the configured provider as an optional intent; deterministic expressions and ES/EN math phrases keep using the V1.2 calculator; hidden or explained with no provider configured. | A-13; L-11 follow-up | Demo verbose math prompt with a configured provider and clean zero-provider fallback; no network or provider use when calculator handles the input; fixture tests. |

**Exit criteria:** slices V4.1–V4.4 done (V4.5–V4.6 optional): H4 validated in the product; streaming
responses, working cancellation, no credentials stored by Bloodstream, at least two providers
tested manually, and a clean experience with zero providers configured.

---

## Phase 5 — File search and system `[ ]`

**Objective:** filename and folder search at target latency, grown from a working local index to
the 1M-name scale target.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V5.1 File name search core** | Blood indexer walks home + Applications with ignore rules (`.gitignore`, `node_modules`, `Library/Caches`, etc.), on-disk index, `pkg/watch` FSEvents updates; ranked search; open, reveal, copy path actions. | L-09 | Demo finding files and opening/revealing/copying path; created/deleted files appear/update in index; restarts keep index. |
| `[ ]` | **V5.2 Scale & Full Disk Access** | 1M-name synthetic benchmark; optional Full Disk Access onboarding with clear explanation and graceful degradation; decide external-volume scope. | L-09; RNF-02, RNF-06, S-03 | 1M-name search ≤ 50 ms p95; incremental updates without sustained CPU spikes > 5%; no index data loss across restarts; permission copy reviewed. |

**Exit criteria:** V5.1–V5.2 done; 1M-name index with search ≤ 50 ms p95; incremental updates
without sustained CPU spikes > 5%; no index data loss across restarts.

---

## Phase 6 — 1.0 and polish `[ ]`

**Objective:** an installable, dependable app for daily use, finished slice by slice.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V6.1 Onboarding & permission flow** | First-run onboarding and permission flow (Accessibility, Full Disk Access, etc.) with clear explanations and graceful degradation; also covers S-03 items not already added in earlier slices. | S-03 | Fresh-install demo on a clean account; each permission explained and optional. |
| `[ ]` | **V6.2 Themes & accessibility** | Light/dark/transparency theme; VoiceOver labels; full keyboard navigation; IME/accents QA. | S-06; accessibility | Demo both themes, VoiceOver, and keyboard-only use. |
| `[ ]` | **V6.3 Packaging & updater** | Ad-hoc signed zip plus an in-app updater (own Swift module; no Sparkle, no Developer ID); opt-in update checks. | S-04 | Zip installs on a clean machine (one-time Open Anyway); updater verifies the Ed25519-signed release manifest, installs only on user confirmation, and runs checks only on request or explicit opt-in. |
| `[ ]` | **V6.4 Data management & shortcuts** | Settings export/import, data backup, history cleanup, "delete all data"; configurable keyboard shortcuts. | S-02; ADR-0007 validation | Demo export/import and delete-all; privacy review: no unexplained traffic, `0700`/`0600` permissions, no sensitive data in logs. |
| `[ ]` | **V6.5 Emoji picker (optional)** | Emoji picker as a Lua extension/example if time allows. | C-08 | Optional as time allows. |
| `[ ]` | **V6.6 Release QA & upgrade policy** | Manual QA checklist; 0 open P0/P1 bugs; pinned Blood version and upgrade policy; 1.x roadmap sketched. | all | QA checklist passed; release notes; ADRs updated. |

**Updater decision (ad-hoc, no Apple fee):** the updater lives in `apps/macos/Sources/Updater/` and reads an Ed25519-signed manifest published with each GitHub release (zip SHA-256, version, channel; public key in the app). On request or opt-in it checks, notifies (Update / Later / Skip), downloads the zip, verifies it, atomically replaces the bundle and relaunches. Without Developer ID, the first install requires Privacy & Security → Open Anyway, and ad-hoc updates may re-prompt TCC permissions (revisit S-05 if that becomes a problem). Developer ID signing and notarization (S-05) are deferred.

**Exit criteria:** ad-hoc zip installable build with working opt-in updater; manual QA checklist passed; 0 open P0/P1 bugs;
ADRs updated and a 1.x roadmap sketched.

---

## Post-1.0 — Conversions (L-12) `[ ]`

**Objective:** extend the calculator beyond expressions into conversions, keeping the core app
offline unless the user explicitly triggers a network action.

| Status | Slice | Outcome / human demo | Features | Evidence / exit criteria |
|--------|-------|----------------------|----------|--------------------------|
| `[ ]` | **V7.1 Unit conversion** | Offline unit conversions (length, mass, temperature, data, time, etc.) from the panel; deterministic parsing and formatting consistent with V1.2 calculator. | L-12 (offline part) | Demo representative unit conversions; accuracy corpus green; no network. |
| `[ ]` | **V7.2 Currency & live conversion** | Currency rates and other live conversions only on explicit user action with opt-in network per RNF-09; clear source/date and offline fallback/error. | L-12 (live part); RNF-09 | Demo opt-in conversion and offline error; no request without explicit action; privacy review. |

**Exit criteria:** L-12 done; unit/currency corpus green; no network without explicit user action.

---

## Risks and mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Blood is pre-alpha and breaks compatibility. | High | Pin compiler version; isolate engine behind JSON-RPC; CI with `blood test`; upgrade budget per phase. |
| `pkg/lua` is incomplete or changes. | Medium | Validate in V0.2; own stable host API; H3 fallback; contribute fixes upstream. |
| `pkg/objc`/FFI does not cover what is needed. | Medium | Keep macOS integration in Swift (H2 fallback); engine avoids FFI by default. |
| The promised speed does not materialize. | Medium | Measure inside V0.1 and every affected slice; set NFR targets against measured local baseline. |
| AI provider CLIs/APIs change (OpenCode, Claude, Gemini…). | Medium | Isolated adapter module per provider; pin tested versions in docs; generic command-template fallback. |
| Scope creep (launchers have dozens of features). | High | FEATURES.md with priorities and non-goals; small slices with explicit demo and exit criteria. |
| Horizontal PRs pile up without user-visible value. | High | ADR-0009: one slice = one demonstrable capability; Definition of Done enforced before merging; no speculative skeletons. |
| A slice grows too large to review. | Medium | Target ≤ 2–3 days per slice; split by user-visible capability, never by layer; one PR per slice. |
| macOS TCC permission friction. | Medium | Guided onboarding; ask for permissions only when a feature is used; graceful degradation. |
| Third-party code/assets overlap. | Low | Independent implementation: no third-party assets, icons, code, or text. |

## How to keep things on track

1. When starting a slice, mark it `[~]` in this file (and the phase `[~]`) and its features
   `In progress` in [FEATURES.md](FEATURES.md).
2. Each slice PR includes its human demo checklist (steps + expected result), tests, and recorded
   measurements for affected NFRs.
3. Record every relevant technical decision as a new ADR in [adr/](adr/) (use the template).
4. Every slice/benchmark leaves aggregates in `docs/spikes/` or `bench/results/` with date and
   machine; raw data stays in `.local/`.
5. Mark a slice `[x]` only after its demo passes on `main`; never merge a slice as non-functional
   intermediate PRs.
6. When closing a phase: update status, write brief closing notes in this roadmap, and review
   risks.
