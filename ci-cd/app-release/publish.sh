#!/usr/bin/env bash
# Publishes one checked ZIP as a GitHub Release. Existing releases are never changed.
#
# Usage: publish.sh <file prefix> <title> <version> <directory with the ZIP and its .sha256 file>
# Runs in the app's checkout of the released commit. Needs GH_TOKEN with "contents: write" and the usual GITHUB_* variables.
set -euo pipefail

name="$1" title="$2" version="$3" directory="$4"
tag="v$version" zip="$name-v$version.zip" notes="docs/releases/v$version.md"
(cd "$directory" && sha256sum -c "$zip.sha256")
test -s "$notes"
state="$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq ".[] | select(.tag_name == \"$tag\") | if .draft then \"draft\" else \"published\" end")"
case "$state" in
  '') ;;
  published)
    # Another run was faster. Its files must be complete; they are not replaced.
    existing="$(mktemp -d)"
    gh release download "$tag" --repo "$GITHUB_REPOSITORY" --pattern "$zip" --pattern "$zip.sha256" --dir "$existing"
    (cd "$existing" && sha256sum -c "$zip.sha256")
    echo "Release $tag already exists. Raise src/VERSION for a new one."
    exit 0
    ;;
  *) echo "::error::Release $tag has an unexpected state: $state"; exit 1 ;;
esac
if git show-ref --verify --quiet "refs/tags/$tag" && [[ "$(git rev-parse "refs/tags/$tag^{commit}")" != "$GITHUB_SHA" ]]; then
  echo "::error::Tag $tag belongs to another commit."
  exit 1
fi
flags=(--latest)
if [[ "$version" == *-rc.* ]]; then flags=(--prerelease --latest=false); fi
gh release create "$tag" "$directory/$zip" "$directory/$zip.sha256" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --title "$title $tag" --notes-file "$notes" "${flags[@]}"
