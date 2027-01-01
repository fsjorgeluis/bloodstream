## REMOVED Requirements

### Requirement: Extension manifest discovery and validation
**Reason**: V1.1 product scope excludes Lua extensions; manifest discovery was validated only in the Phase 0 disposable spike (V0.2).
**Migration**: Deferred to Phase 3 (V3.1); the product engine does not load extension folders until the product extension slice adds this capability again.

### Requirement: Extension commands are searchable
**Reason**: V1.1 product search returns applications only.
**Migration**: Deferred to Phase 3 (V3.1); product `query` will include extension commands when the extension slice reintroduces them.

### Requirement: Host API and permission enforcement
**Reason**: V1.1 product scope excludes Lua extensions.
**Migration**: Deferred to Phase 3 (V3.1/V3.2) with the product `LuaExtensionHost` and permission guard.

### Requirement: Sandboxed Lua subset and documented capabilities
**Reason**: V1.1 product scope excludes Lua extensions.
**Migration**: Deferred to Phase 3 (V3.1/V3.2); the validated subset remains documented in DESIGN §7 and the Phase 0 report.

### Requirement: Resource limits and failure isolation
**Reason**: V1.1 product scope excludes Lua extensions.
**Migration**: Deferred to Phase 3 (V3.2) with the product extension host limits.

### Requirement: VM lifecycle and bounded residency
**Reason**: V1.1 product scope excludes Lua extensions.
**Migration**: Deferred to Phase 3 (V3.2) with the product extension host lifecycle.

### Requirement: Per-extension storage isolation and persistence
**Reason**: V1.1 product scope excludes Lua extensions; product database schema starts at version 1 with `meta` and `usage` only.
**Migration**: Deferred to Phase 3 (V3.1/V3.2), which will add an additive schema migration for `ext_storage`.

### Requirement: Extension execution latency budget
**Reason**: V1.1 product scope excludes Lua extensions.
**Migration**: Deferred to Phase 3 (V3.2); latency measurement returns with the product extension host.
