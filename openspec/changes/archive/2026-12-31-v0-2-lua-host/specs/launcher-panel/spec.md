## MODIFIED Requirements

### Requirement: Results list rendering and keyboard navigation
The panel SHALL render up to 20 result rows. Each row MUST show its title and subtitle, with a visible selection highlight: app rows MUST show the app icon, and extension command rows MUST show a distinct non-app indicator instead of an app icon. The user MUST be able to move the selection with the up and down arrow keys and invoke the selected row's default action with `Enter` (opening the app for app rows and running the extension command for extension command rows).

#### Scenario: Results are rendered
- **WHEN** the query returns items
- **THEN** each visible row shows its title, subtitle, and either the app icon for app rows or the distinct non-app indicator for extension command rows, and the first item is selected

#### Scenario: Moving the selection
- **WHEN** results are visible and the user presses the down or up arrow key
- **THEN** the selection moves to the next or previous row and stays within bounds

#### Scenario: Invoking the selected result
- **WHEN** results are visible and the user presses `Enter`
- **THEN** the default action of the selected row is invoked (opening the app for app rows, running the extension command for extension command rows)

#### Scenario: No matches for a non-empty query
- **WHEN** the user types a non-empty query that matches no applications or extension commands
- **THEN** the panel shows an explicit no-results state and `Enter` does nothing

#### Scenario: Empty query shows an empty panel
- **WHEN** the query is empty or contains only whitespace
- **THEN** the results list is empty and no no-results message is shown

## ADDED Requirements

### Requirement: Extension command results and execution
The panel SHALL render extension command results with their title and extension name and a distinguishable non-app indicator, keep them navigable with the existing arrow keys, and on `Enter` send `extension.run` for the selected extension item instead of `action.run`. On a successful response the shell SHALL execute the returned effects in order: `clipboard.write` copies its value to the macOS pasteboard, `toast` displays a visible toast, and any returned declarative view is displayed in the panel (toast text, text view, or list rows showing title and subtitle). On an error response the panel SHALL display a visible, readable error message and remain usable. The engine MUST NOT perform pasteboard writes or rendering; the shell owns these macOS actions. Extension result rows, view content, toasts, and errors SHALL expose accessible labels for VoiceOver.

#### Scenario: Execute an extension command from the panel
- **WHEN** the user types a matching keyword, selects the extension command row, and presses `Enter`
- **THEN** the shell sends `extension.run` with that extension and command id and shows the returned view or toast

#### Scenario: Clipboard effect is executed by the shell
- **WHEN** the selected extension returns a `clipboard.write` effect with value `"hello"`
- **THEN** the shell writes `"hello"` to the macOS pasteboard after the response

#### Scenario: Toast effect is visible
- **WHEN** the selected extension returns a `toast` effect with value `"saved"`
- **THEN** the panel displays a visible toast containing `"saved"`

#### Scenario: List or text view is shown
- **WHEN** the selected extension returns a text view or a list view
- **THEN** the panel displays the text or the list rows with their titles and subtitles

#### Scenario: Permission denial is visible and panel stays usable
- **WHEN** the selected extension run fails with `EXT_PERMISSION_DENIED`
- **THEN** the panel shows a readable permission error and remains usable for another query or Esc to hide

#### Scenario: Limit or script error is visible and engine keeps working
- **WHEN** the selected infinite-loop or crashing fixture fails with `EXT_LIMIT_EXCEEDED` or `EXT_SCRIPT_ERROR`
- **THEN** the panel shows a readable error, and after hiding or retrying the panel still queries apps and runs other extensions

#### Scenario: VoiceOver announces extension content
- **WHEN** VoiceOver is enabled and an extension command result, view, toast, or error is shown
- **THEN** VoiceOver can announce the command row and the resulting message with its accessible label
