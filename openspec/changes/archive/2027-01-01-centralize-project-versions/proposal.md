## Why

Release run 53162077088 rebuilt an older V1.1 tag with Blood 0.0.30 despite its 0.0.26 pin. Maintainers need to merge several PRs safely between releases.

## What Changes

- Track product and build versions in one shared file and detect inconsistent copies.
- Keep CI on main and manual dispatch. Only a manually pushed version tag can initiate publication.

## Capabilities

### New Capabilities

### Modified Capabilities

- `product-packaging` — synchronize version metadata and gate releases on validated tags.

## Impact

V1.1 packaging maintenance covers manifests, bundle, engine and shell metadata, tests, scripts, workflows, README and AGENTS. Demo a clean sync, deliberate drift and two merges without publication. No hypothesis, runtime NFR, API or dependency changes.
