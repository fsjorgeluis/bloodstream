# ADR-0012 — Shell settings ownership and guided Spotlight handoff

- **Status:** Accepted
- **Date:** 2027-01-02
- **Phase:** 1
- **Related:** ADR-0009, ADR-0011, V1.3, L-01, S-01, S-02, S-06

## Context

V1.3 settings must be available when the engine is unavailable and must recover the launcher
shortcut independently of engine storage. Appearance choices and the global shortcut belong to the
macOS shell. Spotlight shortcuts are configurable in System Settings, but the reviewed Apple
developer documentation exposes search/indexing APIs rather than a supported API to inspect,
replace, or restore the system's Spotlight activation shortcut. Documented user control is through
Keyboard Shortcuts in System Settings. Automatic transfer therefore cannot establish reliable
identity, exact reversal, external-edit detection, or interruption recovery.

## Decision

Bloodstream owns a versioned JSON preferences file named `launcher-preferences.json` in the
resolved Bloodstream application support directory, including `BLOODSTREAM_DATA_DIR` when set.
Writes are atomic. The directory uses mode `0700` and the file uses mode `0600`. The shell owns
shortcut, appearance, accent, and transparency values; engine storage and RPC remain unchanged.

Spotlight adoption uses guided setup. Bloodstream opens Keyboard Shortcuts in System Settings,
explains that the user may change or disable Spotlight's search shortcut, and asks the user to
return and select the intended combination. The app validates that candidate as its own hotkey
before registering or saving it. Bloodstream does not read or write private system preferences,
use UI scripting, or request elevated or Accessibility permissions for this flow.

## Alternatives considered

| Alternative | Why not (or why not now) |
|-------------|--------------------------|
| Store settings in the engine database | Settings must work and recover before engine readiness; it also couples shell lifecycle to engine storage. |
| Automatically replace Spotlight shortcuts | No supported public API and no evidence for reliable identity, exact restoration, or safe external-edit recovery. |
| Read or write undocumented preference keys | Private implementation details can change and cannot meet the required safety guarantees. |
| UI scripting System Settings | Requires Accessibility permission and does not provide a stable transactional API. |

## Consequences

- **Positive:** settings remain usable without the engine; persistence is local and permission-limited; Spotlight changes remain under direct user control.
- **Negative / costs:** guided setup requires a manual System Settings visit and manual restoration if the user later wants Spotlight's previous shortcut.
- **Things to keep in mind:** malformed preference values fall back independently to safe defaults; file write failures must leave the active binding and prior file intact.

## Validation

| System configuration | Apple-documented behavior | Shipping decision |
|----------------------|---------------------------|-------------------|
| Default | The system shortcut is documented; system shortcuts are changed in Keyboard Shortcuts. | Show the user the System Settings route; do not assume the documented default is still active. |
| Custom | Users can assign another combination in System Settings. Apple does not document an API for reading the active Spotlight binding. | Ask the user to record the chosen combination after returning. |
| Disabled | Users can uncheck a shortcut in System Settings. Apple does not document a supported app API to detect that state. | Let Carbon registration decide whether the candidate is available; preserve the current binding on failure. |
| Conflicting | Apple documents that a shortcut shared with another command may not work. The documentation gives no conflict ownership or transaction API. | Explain registration failure and allow retry after the user resolves the conflict. |
| Externally edited | Apple documents editing in System Settings, but no public notification or compare-and-restore contract for this system binding was found. | Leave edits under user control and provide manual restoration guidance. |

Evidence reviewed 2027-01-02: [Apple Support: customize macOS keyboard shortcuts](https://support.apple.com/en-nz/guide/mac-help/mchlp2262/27/mac/27)
documents enable/disable, replacement, and conflict behavior; [Apple HIG: Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards/)
documents standard system shortcut behavior; [Apple Search Kit documentation](https://developer.apple.com/documentation/coreservices/search_kit)
documents search/index APIs and does not expose activation-shortcut management. No live system
preferences were changed during this documentation review; the configuration table records the
evidence available without a disposable account.

Swift tests cover defaults, independent malformed-value fallback, persistence, file permissions, and
write failures. The manual demo covers guided setup, candidate retry, and manual restoration
instructions. Reopen this decision only if Apple documents a supported API that satisfies identity,
immediate effect, exact reversal, restart recovery, external-edit handling, and permission criteria.
