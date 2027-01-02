# FEATURES — Bloodstream

> Last updated: 2027-01-01 · Status: draft v0.2
> Related docs: [ROADMAP.md](ROADMAP.md) · [DESIGN.md](DESIGN.md) · [adr/](adr/README.md)

Feature catalog with priority, phase, and status. It is used to decide what gets built and what is
explicitly out of scope, and to track progress.

Features are delivered in **vertical slices** (ADR-0009): the ordered slice list lives in
[ROADMAP.md](ROADMAP.md), and a feature moves to `In progress` when its slice starts and to `Done`
only when the slice's end-to-end human demo passes on `main`.

## Legend

**Priority**
- **P0** — required for the MVP (Phase 1).
- **P1** — important, planned for phases 2–5.
- **P2** — desirable, as time allows.
- **P3** — idea / post-1.0, not planned.
- **No** — explicitly out of scope.

**Status**
- `Hypothesis` — to be validated in Phase 0.
- `Proposed` — planned, not started.
- `In progress` — active work.
- `Done` — implemented and tested.
- `Descoped` — out of scope.

**Phase:** `0`…`6` as defined in [ROADMAP.md](ROADMAP.md).

---

## 1. Scope at a glance

| Capability area | Bloodstream | Phase |
|-----------------|-------------|-------|
| App and command launcher | Yes — core | 1 |
| Calculator | Yes — core | 1 |
| Clipboard history, snippets, quicklinks | Yes — core | 2 |
| Extensions | Yes — own format, sandboxed Lua with declarative API | 3 |
| AI (chat, quick actions, extension AI functions) | **Optional** — uses a user-provided provider (OpenCode, Claude, Gemini, or custom command); no provider configured means no AI and a fully working launcher | 4 |
| File name search | Yes — own index in the Blood engine | 5 |
| System actions | Basic set | 2 |
| Window management, screenshots | Post-1.0 | — |
| Notes, calendar, contacts, dictionary, translator | Lua community extensions | post-1.0 |
| Voice dictation | Not in v1 | — |
| Local AI model management | Not in v1 (may be used through a configured provider) | — |
| Accounts, cloud sync, teams | Never — local-first | — |
| Basic light/dark theme | Yes; theme editor post-1.0 | 6 |
| Third-party TypeScript/React launcher extensions | Not compatible | — |

### AI principles

- **AI is optional.** Every non-AI feature works with no provider configured and no network access.
- **The user provides the AI.** Bloodstream ships adapters for common AI tools already installed by
  the user (OpenCode, Claude, Gemini) plus a generic command-template adapter for anything else.
  The user's own plan/subscription/keys stay in their tool; Bloodstream never stores credentials.
- **Transparent.** The user sees what context is sent and to which provider; AI output never leaves
  the machine except through the provider the user configured.

---

## 2. Features

### Launcher and interface

| ID | Feature | Priority | Phase | Status | Notes |
|----|---------|----------|-------|--------|-------|
| L-01 | Configurable global hotkey (show/hide panel) | P0 | 1 | In progress | Swift Carbon registration; recorder rejects reserved `⌘,`, preserves the active binding on registration/persistence failure, and restores the saved binding on launch. Full collision/recovery/manual shortcut demo remains in V1.3 |
| L-02 | Non-activating panel, multi-monitor and multi-Space | P0 | 1 | Done | **V1.1 product (automated + human visual/VoiceOver sign-off complete, 2027-01-01):** borderless non-activating `NSPanel` on the pointer display across Spaces/full-screen with focus restore and outside-click hide, styled with the "pulse / stream" tokens, vibrancy panel, flow hairline, selection rail, flow bar, and states from `docs/UI_DESIGN.md`; automatic light/dark + Reduce Motion/Transparency + accessibility labels. V1.3 Settings now exposes persisted appearance/accent/transparency controls. |
| L-03 | Fuzzy search over apps and commands with ranking | P0 | 1 | Done | **V1.1 product (automated + human demo sign-off complete, 2027-01-01):** app-only `query` with `pkg/fuzzy`, deterministic score/title/path ordering, 85% relative cutoff, score floor 60 for 3+ chars, limit clamp 1..20, and app item shape. Usage-aware ranking is V1.5; extension command search returns in Phase 3 |
| L-04 | Launch apps and activate existing instance | P0 | 1 | Done | **V1.1 product (automated + human demo sign-off complete, 2027-01-01):** `action.run` open effect executed by the shell via `NSWorkspace` (activates existing instance), cached 28 pt icons, usage persisted in SQLite product schema `1` (`meta` + `usage`, `0700`/`0600`); usage does not alter ranking until V1.5 |
| L-05 | Built-in commands (settings, quit, restart engine, reveal app…) | P0 | 1 | Proposed | |
| L-06 | Adaptive ranking from usage history | P1 | 1–2 | Proposed | Frequency + recency weight, stored in SQLite |
| L-07 | Aliases and keywords per command | P1 | 2 | Proposed | |
| L-08 | Action panel on the selected result (`⌘K`) | P1 | 2 | Proposed | Open, reveal in Finder, copy path, etc. |
| L-09 | File and folder search by name | P1 | 5 | Proposed | Blood index + FSEvents (`pkg/watch`) |
| L-10 | Full-text search inside files | P3 | post-1.0 | Proposed | Needs text indexing (like `bgrep`) |
| L-11 | Calculator (expressions, parentheses, %, functions, deterministic ES/EN math phrases) | P0 | 1 | Done | **V1.2 complete (2027-01-01):** pure Blood parser/evaluator, deterministic ES/EN phrase lowering, query result and panel copy flow; user-tested demo passed. Numeric scalar results; no `eval`. Open-ended semantic NL math is assigned to V4.6 (optional AI, A-13); symbolic calculus and graphing are possible future enhancements if the product adds graphing |
| L-12 | Unit/currency conversion | P2 | post-1.0 | Proposed | Offline unit conversion is V7.1; currency/live rates (and date/live conversions) are V7.2 with network opt-in only on explicit user action (RNF-09) |
| L-13 | Search history / favorites | P2 | 2 | Proposed | |

### Clipboard, snippets, and quicklinks

| ID | Feature | Priority | Phase | Status | Notes |
|----|---------|----------|-------|--------|-------|
| C-01 | Clipboard capture (text, links, images) | P1 | 2 | Proposed | Watcher in Swift; ignore *concealed/transient/auto-generated* items |
| C-02 | Persistent local history with fuzzy search | P1 | 2 | Proposed | SQLite in `~/Library/Application Support/Bloodstream` |
| C-03 | Filters by type (text, link, image, color) | P2 | 2 | Proposed | |
| C-04 | Actions: paste, paste as plain text, copy, delete, pin | P1 | 2 | Proposed | |
| C-05 | Snippets with keyword, hotkey, and insertion into the active app | P1 | 2 | Proposed | Accessibility or pasteboard + ⌘V |
| C-06 | Quicklinks: URL templates with placeholders | P1 | 2 | Proposed | |
| C-07 | Snippet placeholders (`{clipboard}`, `{date}`, `{uuid}`) | P2 | 2 | Proposed | |
| C-08 | Emoji picker | P2 | 6 | Proposed | Can be a Lua extension |
| C-09 | Configurable retention (item count / days) | P1 | 2 | Proposed | Privacy and disk usage |

### Extensions (Lua)

| ID | Feature | Priority | Phase | Status | Notes |
|----|---------|----------|-------|--------|-------|
| X-01 | Load local extensions (`manifest.json` + Lua) | P1 | 3 | In progress | Isolated `pkg/lua` VM; see H3 and ADR-0002. V0.2 spike validates manifest discovery/validation, fixture commands, and failures isolated from app search/engine (human demo passed; product slice V3.1 pending) |
| X-02 | Declarative host API: list, detail, form, toast, actions | P1 | 3 | In progress | Host renders; Lua never draws. V0.2 spike covers read-only `toast`/`text`/`list` views plus ordered `toast`/`clipboard.write` shell effects (human demo passed); detail/form/actions remain Phase 3 |
| X-03 | Explicit permissions and per-VM limits (steps, memory, time) | P1 | 3 | In progress | Enforced in `lua.Host`, not in Lua. V0.2 manifest permissions enforced with denial + no side effects/effects; deterministic step/depth/table/memory + host-call deadline limits (`EXT_LIMIT_EXCEEDED`, VM discarded); consent UI stays Phase 3 (human demo passed) |
| X-04 | Extension commands indexed with keywords | P1 | 3 | In progress | V0.2 deterministic keyword/title matching, combined ranking/limit, and `extension` item shape validated; human demo passed |
| X-05 | Hotkeys for extension commands | P2 | 3 | Proposed | |
| X-06 | Manager: install from folder/zip, enable, disable, remove | P2 | 3 | Proposed | |
| X-07 | Per-extension key-value storage | P1 | 3 | In progress | Namespaced by `extension.id`. V0.2 `ext_storage(ext_id, key, value)` SQLite schema v2, get/set scoped storage, isolation + kill/restart persistence, `0700`/`0600`; human demo passed |
| X-08 | HTTP with a domain allowlist declared in the manifest | P2 | 3 | Proposed | Requires `net.http` permission |
| X-09 | `bloodstream new-ext` scaffold and development guide | P2 | 3 | Proposed | |
| X-10 | Example extensions: notes, converter, ask AI | P1 | 3–4 | Proposed | Validate the API; notes and converter in V3.5, ask AI in V4.4 once `ai.ask` exists |
| X-11 | Community extension repository/marketplace | P3 | post-1.0 | Proposed | |
| X-12 | Compatibility with third-party TypeScript/React extension ecosystems | No | — | Descoped | Would require embedding a JS runtime and add significant weight |

### AI (optional, user-provided)

| ID | Feature | Priority | Phase | Status | Notes |
|----|---------|----------|-------|--------|-------|
| A-01 | "Ask AI" command with streaming | P1 | 4 | Proposed | Uses a provider configured by the user; no keys or credits managed by Bloodstream |
| A-02 | Context from active selection, clipboard, or file paths | P1 | 4 | Proposed | Show the user what is being sent |
| A-03 | Provider and model selection from configured providers | P1 | 4 | Proposed | Pending: backend selection/model listing exists in V0.3 partial evidence, but shell/provider/model selection UI is not implemented yet. Depends on what each provider exposes |
| A-04 | Local, deletable conversation history | P2 | 4 | Proposed | |
| A-05 | Host function `ai.ask` for Lua extensions | P2 | 4 | Proposed | Permission `ai.provider` + confirmation |
| A-06 | MCP client for user-configured servers (`pkg/mcp`) | P2 | 4+ | Proposed | Optional |
| A-07 | Bloodstream MCP server so AI tools can use its commands | P3 | post-1.0 | Proposed | |
| A-08 | Built-in provider adapters: OpenCode, Claude, Gemini, plus generic command template | P1 | 4 | In progress | **V0.3 complete via accepted H4 fallback (2026-12-31):** engine bridge + OpenCode ACP adapter (live-verified with OpenCode v2.6.7) + generic command-template adapter (fixture-verified); Claude/Gemini adapters, settings UI, and second real provider deferred; H4 accepted via explicit fallback decision (second real provider deferred to Phase 4). Detect locally installed tools; pin/test known versions |
| A-09 | Disabled state and guidance when no provider is configured | P1 | 4 | Proposed | Pending: V0.3 (via accepted H4 fallback) proves the engine clean zero-provider state; AI commands/guidance UI is not implemented yet. AI commands hidden or explanatory; app unaffected |
| A-10 | Voice dictation | P3 | — | Descoped (v1) | High permission/cost; revisit post-1.0 |
| A-11 | Local AI models managed by Bloodstream | No | — | Descoped (v1) | May be used through a configured provider that supports them |
| A-12 | Agents and scheduled automations | P3 | post-1.0 | Proposed | |
| A-13 | Semantic natural-language calculations (optional AI) | P2 | 4 | Proposed | Open-ended/contextual math phrasing (multi-clause word problems, free-form tips/taxes/discounts, unsupported languages) via V4.6 and the user's configured provider; deterministic expressions/ES-EN phrases stay local in V1.2; hidden/fallback with no provider |

### System and platform

| ID | Feature | Priority | Phase | Status | Notes |
|----|---------|----------|-------|--------|-------|
| S-01 | Launch at login | P0 | 1 | In progress | V1.3 uses `SMAppService.mainApp`; reflects actual state and approval/failure guidance. Full signed-bundle login demo remains |
| S-02 | Settings window (hotkey, theme, engine, AI providers) | P0 | 1 | In progress | V1.3 delivers the accessible shell-owned window, shortcut, appearance/accent/transparency, and guided Spotlight controls. Engine and AI settings remain later scope |
| S-03 | Permission onboarding (Accessibility, Full Disk Access) | P1 | 2–6 | Proposed | Ask only when a feature is used; graceful degradation; full onboarding flow in V6.1 |
| S-04 | Updater (own, ad-hoc) | P1 | 6 | Proposed | Swift shell `Updater/`: Ed25519-signed manifest from GitHub Releases (public key in the app), SHA-256 check, atomic bundle replace + relaunch; manual check by default, opt-in auto-check, user confirms download/install; no Sparkle (needs Developer ID) |
| S-05 | Developer ID signing + notarization | P1 | post-1.0 | Proposed | Deferred: not required by the ad-hoc updater (S-04); revisit if first-install friction or TCC permission resets across updates justify it |
| S-06 | Light/dark theme and transparency | P2 | 6 | In progress | V1.3 adds persisted System/Light/Dark appearance, Indigo/Neutral/System accent, and Translucent/Solid controls; Reduce Transparency still forces an opaque panel |
| S-07 | System actions (sleep, lock, empty trash, restart…) | P2 | 2 | Proposed | |
| S-08 | Window management (move, maximize, snapping) | P3 | post-1.0 | Proposed | Requires Accessibility permission |
| S-09 | Screenshots / OCR | P3 | post-1.0 | Proposed | Requires Screen Recording permission |
| S-10 | Calendar, contacts, dictionary, translator | P3 | post-1.0 | Proposed | Better as Lua extensions |
| S-11 | Notes | P3 | post-1.0 | Proposed | Better as a Lua extension |
| S-12 | Cloud sync / accounts / organizations / teams | No | — | Descoped | Local-first (ADR-0007) |
| S-13 | Telemetry / analytics | No | — | Descoped | ADR-0007 |
| S-14 | Mac App Store (sandbox) as the main channel | No | — | Descoped | Sandbox prevents what a launcher needs; direct distribution |
| S-15 | Intel Mac support | P2 | 6 | Proposed | Primary target: macOS 15+ Apple Silicon (Blood requirement) |

---

## 3. Non-functional requirements (NFRs)

Targets are **provisional**: they are set (or adjusted) against the local baseline measured on the
same machine in V0.1 and refined per slice. Measurement method in
[DESIGN.md](DESIGN.md#10-performance-and-measurement).

| ID | Requirement | Target | Verification slices |
|----|-------------|--------|---------------------|
| RNF-01 | Hotkey → panel visible latency | ≤ 50 ms p95 | V0.1 / V1.1 |
| RNF-02 | Keypress → results latency | ≤ 16 ms p95 at 10k items; ≤ 50 ms p95 at 1M indexed files | V0.1 / V1.1 / V5.2 |
| RNF-03 | Shell ↔ engine JSON-RPC round-trip | ≤ 2 ms p95 | V0.1 / V1.1 |
| RNF-04 | Cold start | Engine ready ≤ 150 ms; first panel frame ≤ 500 ms | V0.1 / V1.1 |
| RNF-05 | Idle memory (total RSS, shell + engine) | ≤ 80 MB without extensions; ≤ 150 MB with 5 extensions | V0.1 / V1.1 / V3.2 |
| RNF-06 | Idle CPU | < 1 % average; no polling faster than 1 Hz (use FSEvents) | V0.1 / V1.1 / V5.2 |
| RNF-07 | Typical Lua command execution | ≤ 5 ms p95 without network; always bounded by step/memory/time limits | V0.2 / V3.2 |
| RNF-08 | App size | ≤ 20 MB (excluding index and cache) | V1.1 / V6.3 |
| RNF-09 | Privacy | No telemetry; no network without an explicit action; data only in `~/Library/Application Support/Bloodstream` | V1.1+ (every slice) |
| RNF-10 | Extension isolation | No OS/network/file access without permission; an extension failure never takes down the engine | V0.2 / V3.2 |
| RNF-11 | Platform | macOS 15+ Apple Silicon (Intel best-effort, post-1.0) | V1.1 |
| RNF-12 | Reliability | Automatic engine restart; no loss of history or settings | V0.1 / V1.1 |

**V0.2 measurement notes (release, reference machine):** RNF-07 — warm `hello` p95 `0.812 ms`
(p50 `0.602 ms`) and warm `patterns` p95 `0.038 ms` (`N=500`), well under the `≤ 5 ms` budget;
infinite-loop cut max `1.589 ms` (`N=20`); cold first run supporting data p50 `5.582 ms` / p95
`6.073 ms` (one launch outlier `56.679 ms`). RNF-10 — permission denial, sandbox globals,
`pcall`-uncatchable limits/deadline, storage-failure fatality, and concurrent ping/query during an
in-flight extension run covered by Blood tests; 2,000 mixed fixture runs kept engine RSS bounded
(final `15.94 MiB`). V0.1 regression: RPC ping p95 `0.0356 ms`, panel show p95 `7.55 ms`,
text-change→results p95 `12.83 ms`, first frame `151.42 ms`, usage persistence after `kill -9`.
Full method/aggregates: `bench/results/2026-12-31-v0-2-lua-host.md`; interactive human checklist
passed in `docs/spikes/poc-report.md`. Follow-up human observations fixed: sparse fuzzy app noise
(`cam` → `Navicat Premium Lite`) now suppressed by an absolute score floor for 3+ char queries,
and `Enter` activates the selected row when the results table has focus after `Tab`.

**V1.1 measurement notes (release, reference machine):** RNF-01 panel show p95 `7.76 ms`
(N=100); RNF-02 text-change→results p95 `13.49 ms` (N=100); RNF-03 `system.ping` p95 `0.036 ms`
(p50 `0.023 ms` / p99 `0.051 ms`, N=100); RNF-04 engine ready `36.75 ms` / first frame
`131.97 ms`; RNF-05 idle shell+engine `63.69 MiB` (app 49.97 + engine 13.72 MiB); RNF-06 idle
CPU `0.030%` over 300 s; RNF-08 app `6012 KiB (5.87 MiB)`; RNF-12 `kill -9`/restart persistence
and clean engine stop on quit verified; 600 s engine RPC soak `0 crashes / 0 protocol errors /
0 stalls` over 46,472 requests (default 1 h soak configurable; full-hour run not completed in
this session). Full method/aggregates:
`bench/results/2026-12-31-v1-1-search-launch-apps.md`; interactive human demo and visual/
VoiceOver sign-off passed on 2027-01-01.

---

## 4. Out of scope (explicit)

- Compatibility with third-party TypeScript/React launcher extension formats or manifests.
- Copying code, assets, icons, or text from any other launcher (independent implementation).
- Accounts, cloud, cross-device sync, organizations, or teams.
- AI subscriptions or credits sold by Bloodstream: AI always runs through a provider the user
  configures (and is optional).
- Mac App Store distribution for the main app.
- Local AI model management and voice dictation in v1.
