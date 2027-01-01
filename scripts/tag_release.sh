#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
cd "$repo"

dry_run=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=1 ;;
    -h|--help)
      echo "usage: $0 [--dry-run]"
      echo "Creates and pushes the annotated v<version> tag for the version in engine/package.blood."
      exit 0
      ;;
    *)
      echo "usage: $0 [--dry-run]" >&2
      exit 2
      ;;
  esac
done

fail() {
  echo "tag_release: $*" >&2
  exit 1
}

"$repo/scripts/sync_versions.sh" --check || fail "version configuration is not synchronized"

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "not inside a git repository"

branch="$(git branch --show-current)"
[[ "$branch" == "main" ]] || fail "must be on main (current branch: ${branch:-detached})"

if [[ -n "$(git status --porcelain)" ]]; then
  fail "working tree is not clean; commit or stash changes first"
fi

git fetch origin main --quiet
git fetch origin --tags --quiet

head_sha="$(git rev-parse HEAD)"
main_sha="$(git rev-parse origin/main)"
[[ "$head_sha" == "$main_sha" ]] || fail "HEAD (${head_sha}) is not equal to origin/main (${main_sha}); merge/pull main first"

version="$(sed -nE 's/^[[:space:]]*version:[[:space:]]*"([^"]+)".*/\1/p' engine/package.blood | head -n 1)"
[[ -n "$version" ]] || fail "could not read version from engine/package.blood"
tag="v${version}"
short_version="${version%%-*}"

plist_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' apps/macos/Resources/Info.plist)"
[[ "$short_version" == "$plist_version" ]] || fail "package version ${version} does not match Info.plist ${plist_version}"

grep -q "^## \\[${version}\\]" CHANGELOG.md || fail "CHANGELOG.md has no section for ${version}"

if git rev-parse -q --verify "refs/tags/${tag}" >/dev/null; then
  fail "tag ${tag} already exists locally"
fi
if git ls-remote --exit-code --tags origin "refs/tags/${tag}" >/dev/null 2>&1; then
  fail "tag ${tag} already exists on origin"
fi

if [[ "$dry_run" -eq 1 ]]; then
  echo "dry-run ok: would create annotated tag ${tag} at ${head_sha} and push it to origin"
  echo "pushing the tag triggers .github/workflows/release.yml"
  exit 0
fi

git tag -a "$tag" -m "Bloodstream ${version}"
git push origin "$tag"
echo "pushed ${tag} at ${head_sha}; .github/workflows/release.yml will validate, build and publish the release"
