## Summary

-

## Design notes

<!-- Key decisions, trade-offs, OpenSpec change, or ADR links. Remove this section if not needed. -->

## How to test

```bash
# Commands to verify the change locally (run only the ones that apply)
openspec validate <change> --strict
(cd engine && blood check && blood test)   # when engine/ exists and changes
(cd apps/macos && swift test)              # when apps/macos/ exists and changes
```

## Verification

- [ ] `openspec validate <change> --strict` (OpenSpec changes)
- [ ] `blood check` and `blood test` in `engine/` (engine changes; once the package exists)
- [ ] `swift test` in `apps/macos/` (shell changes; once the package exists)
- [ ] Slice build/verify scripts or benchmarks when performance or lifecycle is affected

<!-- Check only the commands you actually ran for this change. Leave the rest unchecked and note why. -->

## Risks

<!-- What could go wrong? Mention behavioral changes, migration needs, or "Low risk" if genuinely minor. -->
