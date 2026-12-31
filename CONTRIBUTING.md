# Contributing to Bloodstream

Thanks for your interest in improving Bloodstream. This guide explains how to propose changes,
validate them locally, and open a pull request.

## Project status

Bloodstream is in **Phase 0 (technical validation)**. There is no product code yet and no
installable build. Read [AGENTS.md](AGENTS.md) and [docs/ROADMAP.md](docs/ROADMAP.md) before
starting:

- Planning artifacts (proposals, specs, designs, tasks) live in `openspec/`.
- Architecture decisions live in `docs/adr/`; accepted ADRs are never rewritten.
- Disposable validation code lives in the local-only, gitignored `.local/spikes/` directory and is
  not committed.
- Product code lives in `apps/macos/` and `engine/` only after the Phase 0 gate, unless a
  maintainer explicitly directs otherwise.

## Ways to contribute

- Report a bug using the issue templates.
- Propose a capability or improvement with a feature request.
- Improve documentation, OpenSpec artifacts, tests, or benchmarks.
- Pick up an issue labeled `good first issue` or `help wanted`.

## Ground rules

- Write issues, pull requests, documentation, and code in **English**.
- Keep each pull request focused on one change or OpenSpec slice.
- Follow the [roadmap](docs/ROADMAP.md) and the active OpenSpec change. For planning work, use the
  OpenSpec workflow; do not hand-edit generated command files.
- Never mention third-party launcher names or "the reference app/product" in docs, product, specs,
  or artifacts.
- Never commit `.local/` (raw benchmarks, research, scratch, or Phase 0 spike code), credentials,
  API keys, or provider secrets.
- Do not force-push or overwrite shared history.
- Keep new dependencies, schema or protocol changes, and scope changes aligned with the approval
  rules in [AGENTS.md](AGENTS.md).

## Validate locally

Run the checks that apply to your change. Only check a verification box in the pull request template
if you actually ran that command and it passed.

**OpenSpec changes:**

```bash
openspec validate <change> --strict
```

**Engine changes (once the `engine/` package exists):**

```bash
cd engine && blood check && blood test
```

**Shell changes (once the `apps/macos/` package exists):**

```bash
cd apps/macos && swift test
```

**Performance, lifecycle, or packaging changes:** run the slice build/verify scripts or benchmarks
named by the active change in [docs/ROADMAP.md](docs/ROADMAP.md), using release builds for
benchmarks. Raw benchmark data stays in `.local/`.

## Versioning and releases

Bloodstream uses calendar versions that fit semver syntax:

- stable: `YYYY.MDD.P`
- beta: `YYYY.MDD.P-beta.N`

Rules:

- The middle numeric slot is `MDD`: UTC month without a leading zero followed by the zero-padded
  UTC day. For example, March 3, 2026 is `2026.303.0`; March 18, 2026 is `2026.318.0`;
  October 1, 2026 is `2026.1001.0`.
- `P` starts at `0` and increments for each additional release on the same day.
- The date is the UTC date the version is promoted or tagged, not the date of the original commit.
- Do not use four numeric segments such as `2026.3.18.1`.
- Version 1.0 is a product milestone in [docs/ROADMAP.md](docs/ROADMAP.md), not a separate version
  scheme.

Release automation is not enabled yet. When it is added, releases will be created only through a
manual workflow: beta builds as GitHub prereleases and stable builds after the 1.0 milestone and
manual approval. Nothing is published automatically from a push.

## Changelog

Update [CHANGELOG.md](CHANGELOG.md) under `## [Unreleased]` in the same pull request that changes
user-facing behavior, tooling, or documentation. When a release is cut, the maintainer moves the
relevant entries under the new version heading with its date.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Pull requests

1. Create a branch from `main` and make your change.
2. Run the applicable local checks and update `CHANGELOG.md`.
3. Open a pull request using the repository template. Complete every section and check only the
   verification items you ran.
4. Link related issues when they exist (for example `Closes #123`).
