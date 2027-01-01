## MODIFIED Requirements

### Requirement: Product app bundle from product sources
A clean checkout SHALL build the product `Bloodstream.app` from `engine/` and `apps/macos/`
without reading anything under `.local/`. The build MUST compile the Blood engine and Swift shell
in release configuration, assemble `Bloodstream.app` with the shell executable at
`Contents/MacOS/Bloodstream` and the engine executable `bloodstream-engine` in the same
directory, write the product `Info.plist` from `apps/macos/Resources/`, ad-hoc sign the bundle,
and verify the signature. A development entry script under `scripts/` MUST support building
without opening the app when requested.

#### Scenario: Clean-checkout product build
- **WHEN** a developer runs the product build script from a clean checkout with Blood `0.0.30` and the Swift 6.4 toolchain and `.local/` absent
- **THEN** the script builds both executables in release configuration, assembles and ad-hoc signs `Bloodstream.app`, and the signature verification succeeds

#### Scenario: Bundle layout and identity
- **WHEN** the assembled bundle is inspected
- **THEN** `Contents/MacOS/` contains both `Bloodstream` and `bloodstream-engine`, and `Info.plist` declares bundle identifier `com.bloodstream.app`, `LSUIElement` true, and minimum system version `15.0`

#### Scenario: Build without opening
- **WHEN** the build script is invoked with `--no-open`
- **THEN** it produces the signed bundle and does not launch `Bloodstream.app`
