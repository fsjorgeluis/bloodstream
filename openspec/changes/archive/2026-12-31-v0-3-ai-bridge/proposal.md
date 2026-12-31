## Why

H1–H3 are validated, and H4 (optional AI through user-provided providers) and the V0.3 AI bridge proof are the final Phase 0 slice. Bloodstream must prove the engine-side provider bridge — configurable providers, streaming, cancellation, timeout, model selection where exposed, and a clean zero-provider state — without tying the product to any single AI CLI or requiring AI at all. Because the AI user experience is still undecided and no second real provider is available on the reference machine, this change intentionally implements only the engine bridge and adapters, leaves Swift/panel UI untouched, and closes V0.3/H4 via the accepted H4 fallback decision (OpenCode live + command-template fixture; second real provider deferred) after the engine/RPC human demo checklist passes.

## What Changes

- **ROADMAP slice:** V0.3 — AI bridge proof (H4, accepted via explicit fallback decision: OpenCode live + command-template fixture; second real provider deferred). Targets the engine-side capability behind `ai.providers.list` / `ai.ask` / `ai.cancel`; the engine/RPC human demo checklist (`demo_v0_3.sh`) passes, and product AI UX/second real provider remain deferred to Phase 4.
- Add an optional, configurable AI provider bridge to the existing V0.1 spike engine (`.local/spikes/v0.1-walking-skeleton/engine/`), with zero, one, or many providers enabled. Providers are configured in `<data_dir>/ai.json` (or the file named by `BLOODSTREAM_AI_CONFIG`), with explicit paths/commands override and discovery in known install locations so a Finder/`open`-launched app can find CLIs.
- Implement the **OpenCode adapter** over `opencode acp` (JSON-RPC/NDJSON over stdio), verified against locally installed OpenCode v2.6.7: model list/selection via ACP `configOptions`/`session/set_config_option`, read-only `mode=plan`, streaming `agent_message_chunk` deltas, `session/cancel`, and process-group termination on cancel/timeout/exit.
- Implement the **generic command-template adapter** (`CommandTemplateProvider`), the ADR-0003 escape hatch: argv-array command with `{model}` and optional `{prompt}` placeholders (prompt via stdin by default), plain-text stdout streaming, cancellation, timeout, and configurable advertised models.
- Add RPC methods `ai.providers.list`, `ai.ask`, and `ai.cancel`, plus notifications `ai.delta`, `ai.done`, and `ai.error`. `ai.done` carries `{cancelled:true}` for cancellation; timeout emits `ai.error` (`AI_TIMEOUT`) and kills the provider process group. Add application error codes `AI_NOT_CONFIGURED` (`-32020`), `AI_PROVIDER_FAILED` (`-32021`), and `AI_TIMEOUT` (`-32022`).
- Keep the clean no-provider state: with no configured/enabled provider, `ai.providers.list` returns an empty or unavailable list and `ai.ask` returns `AI_NOT_CONFIGURED`; the engine, query, extensions, and existing RPC methods keep working. Never store or read credentials, never log prompts/responses/provider stderr, and pass the environment to child processes untouched.
- Add deterministic engine tests using local fixture provider scripts (fake ACP peer and fake command-template CLI) covering streaming, model selection, cancellation, timeout kill, failures, no-provider state, config parsing/validation, concurrency, and stdout purity. Add an optional live OpenCode check script and a one-command engine/RPC human demo checklist (`demo_v0_3.sh`) under `.local/spikes/v0.3-ai-bridge/`.
- Defer: Gemini/Claude/Antigravity adapters, generic product UI/Swift notifications, `ai.ask`/"Ask AI" panel flow, context attachment, conversation history/SQLite tables, `ai.ask` Lua host function, MCP, generic provider UI/settings screen, and any `apps/` or `engine/` product changes.
- Update docs honestly: `docs/ROADMAP.md` (V0.3 closed `[x]` via accepted H4 fallback decision, Phase 0 closing note), `docs/FEATURES.md` (A-08 in progress with V0.3 evidence; A-03/A-09 pending), `docs/DESIGN.md` (V0.3 protocol/config/contracts), `docs/spikes/poc-report.md` (H4 accepted fallback + human checklist results), and ADR-0003 validation/status note only (accepted decision unchanged).

## Capabilities

### New Capabilities

- `ai-bridge`: optional user-provided AI provider configuration and discovery, zero/one/many enabled providers, OpenCode ACP and command-template provider behavior, model listing/selection where exposed, streaming deltas, cancellation, timeout with process-group kill, error/no-provider states, and privacy constraints.

### Modified Capabilities

- `engine-rpc`: add `ai.providers.list`, `ai.ask`, `ai.cancel`, streaming notifications `ai.delta`/`ai.done`/`ai.error`, application error codes `AI_NOT_CONFIGURED` (`-32020`), `AI_PROVIDER_FAILED` (`-32021`), `AI_TIMEOUT` (`-32022`), concurrent streaming without blocking other requests, and parser/param validation.

## Impact

- Affected spike code: `.local/spikes/v0.1-walking-skeleton/engine/` (domain/ports/usecases for AI bridge; adapters for config/OpenCode ACP/command-template/provider process management; RPC handlers and `ENGINE_VERSION` `0.3.0-spike`; Blood tests) plus V0.1/V0.2 script version-expectation updates (`smoke_rpc.sh` and `.local/spikes/v0.2-lua-host/scripts/demo_rpc_v0_2.sh` hello assertions) and new local-only assets under `.local/spikes/v0.3-ai-bridge/` (README, fixture provider scripts, verification script). No Swift shell, `apps/`, or `engine/` product-path changes.
- New protocol surface (approval required, proposed here): methods `ai.providers.list`, `ai.ask`, `ai.cancel`; notifications `ai.delta`, `ai.done`, `ai.error`; application error codes `-32020`/`-32021`/`-32022`. Protocol major version stays `1`.
- New local config: optional `<data_dir>/ai.json` (`schema: 1`, 0700/0600 where created) or `BLOODSTREAM_AI_CONFIG`; no new SQLite schema/migrations, no new Blood package dependencies, no network calls except through a user-invoked `ai.ask`/provider model listing.
- Affected local assets: `.local/spikes/v0.3-ai-bridge/` README, fixtures, `verify_v0_3.sh`, `demo_v0_3.sh`, and `live_opencode_check.sh`.
- Affected docs: `docs/ROADMAP.md`, `docs/FEATURES.md`, `docs/DESIGN.md`, `docs/spikes/poc-report.md`, `docs/adr/0003-user-provided-ai-providers.md` (validation notes only).
- H4 is accepted via the explicit fallback decision recorded in ROADMAP H4 row and ADR-0003 Validation: OpenCode is the only real provider verified on this machine; the command-template adapter is verified with local fixtures; no second real provider is available and is deferred to Phase 4 (this supersedes the earlier generic-command-template-only fallback for Phase 0 closure). V0.3 is closed `[x]` via the engine/RPC human demo checklist; second-provider/adapter and product AI UX/settings/history/context/MCP/`ai.ask` work remain deferred to Phase 4.
