#!/usr/bin/env python3
"""CLI front end for the Bloodstream headless E2E harness."""

from __future__ import annotations

import argparse
import sys

from .harness import run_scenario
from .scenarios.registry import SCENARIOS


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="scripts/e2e.sh",
        description="Headless end-to-end scenarios for Bloodstream (engine and real app UI).",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("list", help="list available scenarios")
    run = subparsers.add_parser("run", help="run one scenario")
    run.add_argument("scenario", help="scenario name from `scripts/e2e.sh list`")
    run.add_argument("--no-build", action="store_true", help="reuse existing engine/app builds")
    run.add_argument("--keep", action="store_true", help="retain the temp work dir under $TMPDIR")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.command == "list":
        for name in sorted(SCENARIOS):
            scenario = SCENARIOS[name]
            print(f"{name:<18} {scenario.DESCRIPTION}")
        return 0
    if args.command == "run":
        scenario = SCENARIOS.get(args.scenario)
        if scenario is None:
            print(f"unknown scenario: {args.scenario}", file=sys.stderr)
            print("available scenarios:", ", ".join(sorted(SCENARIOS)), file=sys.stderr)
            return 2
        return run_scenario(scenario, no_build=args.no_build, keep=args.keep)
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
