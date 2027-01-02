## 1. Establish feasibility

- [x] 1.1 Run openspec validate add-launcher-settings --strict. Run `scripts/bench_v1_1.sh snapshot` and record `hello_ready_ms` for RNF-04. Record baseline release measurements using scripts/bench_v1_1.sh app and scripts/bench_v1_1.sh idle-app.
- [x] 1.2 Investigate supported Spotlight APIs on macOS 15+ and record evidence per configuration for default, custom, disabled, conflicting and externally edited shortcuts. Select guided setup wherever any design criterion is unproven. Use disposable accounts for live checks, record initial state, restore on success, failure, INT and TERM and verify no residue for all system tests.
- [x] 1.3 Confirm approval for the shell preference format before adding it. Document durable ownership decisions using docs/adr/0000-template.md, index in docs/adr/README.md and link from docs/DESIGN.md.

## 2. Implement shell preferences

- [x] 2.1 Add isolated atomic preferences under apps/macos/Sources/Settings and Swift tests for defaults, permissions, malformed data, persistence and write failures.
- [x] 2.2 Wire App/AppDelegate.swift, menu, panel shortcut and reusable accessible Settings window. Verify focus and engine-independent access.
- [x] 2.3 Update Hotkey/Hotkey.swift and recorder. Test rejection of `⌘,` during recording and both Spotlight adoption flows, checking inline guidance, unchanged bindings and zero system writes. Test capture, cancellation, reset, collisions, rollback, stale callbacks, startup recovery and menu labels. User confirmed the manual checks completed with no observed errors (2027-01-02).
- [x] 2.4 Implement the selected Spotlight flow with guided fallback. Test custom combinations, retries, external changes and manual recovery. For automatic support test restoration and interruption after each mutation. User confirmed the manual checks completed with no observed errors (2027-01-02).
- [x] 2.5 Connect login controls to SMAppService and test all states, reactivation and concurrent requests with fakes.
- [x] 2.6 Apply UI_DESIGN §8 tokens live. Test appearance, accent, solid rendering, accessibility overrides and restart.

## 3. Verify and document

- [x] 3.1 Add isolated UI coverage with fake system services. Swift tests (43/43), release build and RPC smoke pass. Final local GUI reruns passed: `ui-settings` 8/8 and `ui-panel` 30/30, including isolated preferences/data, fixture launch, clipboard restore, process cleanup and LaunchServices cleanup.
- [x] 3.2 Demo menu, ⌘,, VoiceOver, appearance, shortcut reassignment across Spaces, collisions, Spotlight adoption and reversal, restart, quiet login and disablement. Repeat app launch and calculator copy. User confirmed the manual checks completed with no observed errors (2027-01-02).
- [x] 3.3 Repeat all three release benchmarks from 1.1 and compare `hello_ready_ms` and `first_frame_ms` against their baselines and RNF-04 limits. Record RNF-01/02/04/05/06 results, method, hardware, macOS, Blood version, build and limitations in bench/results/2027-01-02-settings.md. Profile the startup/panel path, remove duplicate preference reads and initial theme/layout work, then repeat five panel runs and the 300-second idle sample. Verify RNF-09 locally and keep raw data in .local/.
- [x] 3.4 Update README, docs/ROADMAP.md, docs/FEATURES.md, docs/DESIGN.md and docs/UI_DESIGN.md with verified behavior, scope and recovery. Preserve historical Phase 0 evidence. Run openspec validate add-launcher-settings --strict, git diff --check and git status --short. Verify no secrets, artifacts or persistent test residue.
