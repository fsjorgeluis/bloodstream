# launcher-settings Specification

## Purpose

Lets users control launcher activation, appearance and startup independently of engine availability.

## Requirements

### Requirement: Accessible settings window
Bloodstream SHALL expose one keyboard and VoiceOver accessible Settings window through Settings… in the status menu and ⌘, in the launcher, even during engine failure.

#### Scenario: Reopen Settings
- **WHEN** a user opens Settings twice
- **THEN** the panel hides and the same window comes forward with labeled controls and accessible errors

### Requirement: Live shortcut recording
The recorder SHALL accept a non-reserved key with Command, Option or Control, optionally Shift, suppress launcher activation during capture and support reset to ⌥Space.

The launcher MUST reserve `⌘,` for Settings.

#### Scenario: Reserved Settings shortcut
- **WHEN** the user attempts to assign `⌘,` through recording or either Spotlight adoption flow
- **THEN** reject the combination before changing any registration or system preference, explain the conflict inline and retain the current binding
- **AND** leave Spotlight preferences unchanged

#### Scenario: Commit a binding
- **WHEN** registration and saving succeed
- **THEN** only the new combination toggles the panel immediately and after restart and the menu displays it

#### Scenario: Reject or cancel
- **WHEN** modifiers alone, an unmodified letter or Escape are entered
- **THEN** modifiers continue capture, a letter shows guidance and Escape cancels, preserving the previous binding

#### Scenario: Conflict or save failure
- **WHEN** changing or resetting fails
- **THEN** retain the working shortcut and saved value and explain the failure inline

#### Scenario: Startup collision
- **WHEN** the saved shortcut is unavailable on launch
- **THEN** show its unavailable status and provide Show Panel and Settings through the menu

### Requirement: Adopt the Spotlight search shortcut
Bloodstream SHALL offer explicit adoption of the actual Spotlight search combination, including custom bindings. It MUST leave indexing, other shortcuts and unrelated preferences intact and require no elevated or Accessibility permissions.

#### Scenario: Verified automatic replacement
- **WHEN** reversible replacement is proven for the running system and the user enables Replace Spotlight
- **THEN** explain the persistent effect, preserve both prior bindings, disable only Spotlight search activation by keyboard and activate its combination in Bloodstream across restarts

#### Scenario: Restore safely
- **WHEN** the user switches replacement off or chooses a different shortcut
- **THEN** offer restoration on shortcut change and restore both prior states on switch-off, preserving any external edits and never enabling an originally disabled shortcut

#### Scenario: Interrupted or conflicting transfer
- **WHEN** registration, persistence or restoration fails or a transfer is interrupted
- **THEN** roll back owned changes immediately or on next launch, preserve newer external changes and show recovery instructions for unresolved conflicts

#### Scenario: Guided transfer
- **WHEN** automatic replacement is unverified or unavailable
- **THEN** offer instructions and a link to System Settings, allow manual selection if detection fails and leave system changes to the user
- **AND** after explicit adoption recheck on return, commit only if available, otherwise retain the working binding and offer retry and manual restoration instructions

### Requirement: Login status
Settings SHALL reflect macOS login item state on open, return and after each change. Bloodstream MUST leave login disabled on a fresh install unless already enabled externally.

#### Scenario: Enable and disable
- **WHEN** the user enables login and macOS grants it
- **THEN** the next login starts the launcher with the saved shortcut without opening windows or taking focus
- **AND** disabling prevents subsequent automatic launches

#### Scenario: Pending approval or failure
- **WHEN** approval is pending or registration fails
- **THEN** show the actual state and recovery guidance without reporting success or allowing overlapping requests

### Requirement: Persistent appearance
Settings SHALL apply and persist Appearance (System, Light, Dark), Accent (Indigo, Neutral, System) and Transparency (Translucent, Solid) using UI_DESIGN §8.

#### Scenario: Live update and restart
- **WHEN** a preference changes
- **THEN** the visible UI updates immediately and retains the selection after restart, following system changes in System modes

#### Scenario: Accessibility override
- **WHEN** Reduce Transparency is enabled
- **THEN** force solid rendering without losing the saved preference

#### Scenario: Damaged preferences
- **WHEN** saved values are missing or invalid
- **THEN** use safe defaults for affected values without changing system settings
