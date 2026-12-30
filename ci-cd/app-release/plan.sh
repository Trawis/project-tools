#!/usr/bin/env bash
# Decides what a CI run of an app has to do. Prints GitHub Actions outputs:
#   version  the content of src/VERSION
#   tag      v<version>
#   release  true when this run must publish that version
#   needed   false when only documents changed and nothing is published
#
# Runs in the app's checkout with full history. Needs GH_TOKEN, PUBLISH (true or false), BEFORE and the usual GITHUB_* variables.
set -euo pipefail

version="$(tr -d '\r\n' < src/VERSION)"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]]; then
  echo "::error::src/VERSION is not a valid version."
  exit 1
fi
tag="v$version"
if [[ ! -s "docs/releases/$tag.md" ]]; then
  echo "::error::docs/releases/$tag.md is missing or empty."
  exit 1
fi
if [[ "$GITHUB_REF_TYPE" == tag && "$GITHUB_REF_NAME" != "$tag" ]]; then
  echo "::error::Tag $GITHUB_REF_NAME does not match src/VERSION ($version)."
  exit 1
fi

release=false
if [[ "$PUBLISH" == true ]]; then
  if [[ "$GITHUB_REF" != refs/heads/main && "$GITHUB_REF_TYPE" != tag ]]; then
    echo "::error::Versions are published only from main or from a version tag."
    exit 1
  fi
  # A failed lookup stops the run: it is not a permission to publish.
  state="$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq ".[] | select(.tag_name == \"$tag\") | if .draft then \"draft\" else \"published\" end")"
  case "$state" in
    '') release=true ;;
    published) echo "Release $tag already exists and stays as it is." >&2 ;;
    *) echo "::error::Release $tag has an unexpected state: $state"; exit 1 ;;
  esac
fi

needed=true
if [[ "$release" == false && "$GITHUB_EVENT_NAME" == push && "$GITHUB_REF_TYPE" == branch ]] && git cat-file -e "${BEFORE:-}^{commit}" 2>/dev/null; then
  needed=false
  while IFS= read -r -d '' file; do
    case "$file" in
      docs/*.md | README.md | SECURITY.md | CHANGELOG.md | AGENTS.md | CLAUDE.md | .agents/* | .claude/* | .repo-seed-state.json) ;;
      *) needed=true ;;
    esac
  done < <(git diff --name-only --no-renames -z "$BEFORE" HEAD)
fi
printf 'version=%s\ntag=%s\nrelease=%s\nneeded=%s\n' "$version" "$tag" "$release" "$needed"
