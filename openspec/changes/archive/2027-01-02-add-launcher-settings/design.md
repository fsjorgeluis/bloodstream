## Context

AppDelegate owns the menu and startup. HotkeyManager currently has one Carbon registration. The E2E driver bypasses live registration. V1.3 changes shell lifecycle under ADR-0009 and retains ADR-0011 storage and release boundaries.

## Goals / Non-Goals

Keep settings usable before engine readiness. Preserve focus and user control over system settings. Exclude command search, general themes, engine preferences, new dependencies, RPC fields, errors and SQLite changes.

## Decisions

1. Accessible window and appearance. Retain one AppKit window hosting a SwiftUI settings surface with Appearance, Startup, and Shortcuts navigation, grouped controls, a live panel-token preview, native switches, and a native shortcut recorder. Reuse the panel's canonical pulse drawing in Settings. Hide the panel before activating Settings. Bind existing semantic tokens to shared preferences, observing system appearance, accent and accessibility changes. Exercise keyboard, focus and token changes through Swift tests and a VoiceOver demo.
2. Persistence. Engine storage would delay shortcut recovery. Use an atomic shell preferences file under the resolved Bloodstream data directory including BLOODSTREAM_DATA_DIR (0700 directory, 0600 file). Seek schema approval before introducing the format. Store virtual key code, normalized modifier mask and the three visual choices. Decode independently. Serialize writes and publish UI changes on the main actor. Test malformed values, failed writes and restart in temporary directories.
3. Shortcut lifecycle. Validate recorded and adopted shortcuts through the same check before registration or any Spotlight change. Reject `⌘,` inline because it opens Settings, preserving both bindings. Install one event handler, dispatch only the active registration ID and ignore capture events. Treat unchanged input as a no-op. Reserve the candidate, persist, switch IDs and release the old registration. Undo partial changes on failure and remove registrations on exit. Test with a fake registrar and real Space/display transitions.
4. Spotlight. First investigate public supported mechanisms in a disposable macOS session. A list of enabled shortcuts alone cannot reliably identify custom Spotlight bindings. Require reliable identity, immediate effect, exact reversal, restart recovery and no extra permissions on each supported configuration. Exclude private APIs, undocumented preference writes and UI scripting from shipping. Missing evidence selects guided setup. Carry the explicitly chosen candidate across the visit to Keyboard Shortcuts → Spotlight, recheck once on return and never infer ownership from ⌘Space. Verify with custom and disabled bindings.
5. For a proven automatic path only, serialize operations and durably record original shortcut, enabled state, previous launcher binding, expected state and operation phase before mutation. Compare current state before each compensating action, abort on divergence and retain recovery information until resolved. Never restore an entire system preferences domain. Verify interruption at each stage using fakes.
6. Login. Read SMAppService.mainApp status on activation and after serialized register/unregister operations. Show approval guidance or an unavailable state on failure. Avoid a mirrored Boolean. Use fake service states in tests and verify a signed bundle across login in an isolated account.

## Risks / Trade-offs

- Deletion can bypass restoration. Explain manual recovery before automatic takeover and in README. Guided setup requires manual reversal.
- Ad-hoc signing and bundle relocation may affect login. Record tested locations and limitations.
- Keep file access off the hotkey callback. For RNF-04, compare `hello_ready_ms` from `snapshot` and `first_frame_ms` from `app` separately before and after the change. Compare release app and idle runs with baseline using the same installed apps, timing percentiles and idle sampling. Synthetic panel invocation excludes OS dispatch and cannot establish real shortcut ownership.
