# Extensions

Lua extensions for Bloodstream. The runtime and API are defined in
[DESIGN.md §7](../docs/DESIGN.md#7-lua-extensions) and [ADR-0002](../docs/adr/0002-sandboxed-lua-extensions.md);
implementation starts in Phase 3.

## Format

```
extensions/<extension-id>/
  manifest.json     # schema, id, name, version, permissions, commands
  main.lua          # entry script (or whatever "entry" points to)
  lib/              # optional helper modules
```

## Rules

- Extensions run in isolated `pkg/lua` VMs inside the engine: no OS, filesystem, network, or FFI
  access unless declared in `permissions` (and granted by the user).
- Views are declarative (`list`, `detail`, `form`, `toast`) and rendered by the Swift shell.
- Permissions planned: `ui`, `storage`, `clipboard.read`, `clipboard.write`, `net.http` (with
  `network` domain allowlist), `fs.read` (declared paths), `ai.provider`, `open.url`.
- AI host calls require `ai.provider` and a configured provider; with none configured they fail
  with `AI_NOT_CONFIGURED`.
- No native binaries, no JSX/HTML, no TypeScript/React launcher compatibility.

## Examples

`examples/` holds the three Phase 3 examples: `notes`, `converter`, and `ask-ai`. They are added
when the host API is frozen; until then only a placeholder exists.
