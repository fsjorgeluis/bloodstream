# ADR-0003 — Optional AI through user-provided providers

- **Status:** Accepted (H4 accepted via explicit fallback decision in V0.3, 2026-12-31)
- **Date:** 2026-12-30
- **Phase:** 0 (validation) / 4 (implementation)
- **Related:** [DESIGN.md §8](../DESIGN.md#8-ai-integration-optional-user-provided), [FEATURES.md](../FEATURES.md)

## Context

AI is a useful but **optional** part of a launcher. People who use AI already have a tool and often
a paid plan for it: OpenCode, Claude, Gemini, or others. Forcing a new AI subscription or credits on
top of that is undesirable, and some users have no AI tool at all and should still get a complete
launcher. Storing API keys in a launcher also adds an unnecessary secret-management surface.

## Decision

Bloodstream provides an **optional AI layer that uses a provider the user already has**:

- **No accounts, no credits, no API keys managed by Bloodstream.** The user configures a provider
  they already use; authentication and billing stay in that tool.
- **Provider adapter layer** (`engine/ai/`) with a single internal interface (`available`,
  `list_models`, `start`, `cancel`). Built-in adapters in Phase 4: **OpenCode**, **Claude**,
  **Gemini** (invoking the user's installed CLI in non-interactive/streaming mode) plus a
  **generic command-template** adapter for any other tool.
- **Optional by design:** if no provider is configured or available, AI commands are hidden or
  show a short explanation; every other Bloodstream feature works without AI and without network.
- **Streaming, cancellation, timeout:** requests run as child processes; output is normalized into
  `ai.delta` / `ai.done` / `ai.error` notifications; `ai.cancel` terminates the process group.
- **Transparent context:** selection, clipboard, or file paths are attached only on user action and
  shown before sending.
- **Local history:** conversations stored in local SQLite, deletable, never synced; prompts and
  responses are not logged by default.
- **Extensions:** host function `ai.ask` under permission `ai.provider` with first-use
  confirmation; fails with `AI_NOT_CONFIGURED` when no provider is set.
- **MCP (optional):** the engine can act as a client of user-configured MCP servers (`pkg/mcp`);
  later it may also expose Bloodstream commands over MCP to external AI tools.
- Adding a new provider means implementing one adapter module; nothing else changes.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Own AI subscription or credits | Requires backend, accounts, billing, and is exactly the model the project wants to avoid. |
| Direct calls to model APIs with keys managed by the app | Duplicates key/provider management the user's tool already does; adds secret storage and more configuration. |
| Requiring one specific provider | Ties the product to a tool the user may not have; violates the optional/multi-provider requirement. |
| Bundled local models managed by Bloodstream | High implementation cost (download, runtime, GPU); may still be used later through a configured provider that supports them. |
| No AI at all | Misses a valuable feature users ask for; it can be optional without being absent. |

## Consequences

- **Positive:** zero marginal cost and no backend; no secrets stored; works with whichever AI tool
  the user already pays for; adapters isolate provider changes; complete product without AI.
- **Negative:** depends on each provider tool's CLI/streaming contract and installed version; AI
  unavailable if the user has no tool; behavior varies by provider (model lists, streaming format).
- **Things to keep in mind:** pin and document tested provider versions; always support timeout and
  cancellation; never log prompts/responses or credentials; show what context is sent; keep the
  generic command-template adapter as an escape hatch.

## Validation

- **H4** (spike 0.5): at least two provider adapters working from Blood with streaming, model
  selection, cancellation, and timeout; a clean "no provider configured" state; 0 credentials
  stored by Bloodstream.
- **V0.3 validation (2026-12-31):** the engine-side bridge and RPC surface
  (`ai.providers.list`, `ai.ask`, `ai.cancel`, streaming notifications, error codes) were
  implemented in the disposable spike with an optional read-only local config schema, clean
  zero-provider state, bounded interruptible provider writes, per-provider timeout/cancel,
  process-group cleanup, and no credential/prompt/response persistence. The **OpenCode ACP**
  adapter was live-verified against OpenCode v2.6.7 (model listing/selection, plan mode,
  streaming, cancel, timeout, model rejection); the **generic command-template** adapter was
  verified with deterministic local fixtures only; the engine/RPC human demo checklist
  (`demo_v0_3.sh`) passed 7/7 checks. **Accepted H4 fallback decision (2026-12-31):** H4 is
  accepted via OpenCode ACP live-verified against v2.6.7 + generic command-template adapter
  fixture-verified; no second real provider is available (Claude/Antigravity/other) and second
  real provider work is deferred to Phase 4. This supersedes the earlier "Generic command-template
  adapter only" fallback for Phase 0 closure; product UI/AI UX, settings, history/context, MCP,
  and `ai.ask` for Lua remain deferred to Phase 4. The accepted decision above is unchanged.
- Phase 4: manual check with real installed providers and privacy checklist.
- If H4 fails: keep the generic command-template adapter only and hide AI commands when no provider
  is configured; register a new ADR for any alternative provider mechanism.
