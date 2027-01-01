## MODIFIED Requirements

### Requirement: Results list rendering and keyboard navigation
The panel SHALL render up to 20 result rows. Each row MUST show its title and subtitle, with a visible selection highlight, and app rows MUST show the app icon upright in its natural orientation. The user MUST be able to move the selection with the up and down arrow keys and invoke the selected row's default action with `Enter`, which opens or activates the selected application. Extension command rows, non-app indicators, extension views, toasts, and effects are not part of the product in this slice.

#### Scenario: Results are rendered
- **WHEN** the query returns items
- **THEN** each visible row shows its title, subtitle, and the app icon, and the first item is selected

#### Scenario: App icon renders upright
- **WHEN** a result row displays an application icon with asymmetric top and bottom halves
- **THEN** the icon's top half appears above its bottom half, matching the icon's natural orientation

#### Scenario: Moving the selection
- **WHEN** results are visible and the user presses the down or up arrow key
- **THEN** the selection moves to the next or previous row and stays within bounds

#### Scenario: Invoking the selected result
- **WHEN** results are visible and the user presses `Enter`
- **THEN** the default action of the selected app row is invoked

#### Scenario: No matches for a non-empty query
- **WHEN** the user types a non-empty query that matches no applications
- **THEN** the panel shows an explicit no-results state and `Enter` does nothing

#### Scenario: Empty query shows an empty panel
- **WHEN** the query is empty or contains only whitespace
- **THEN** the results list is empty and no no-results message is shown
