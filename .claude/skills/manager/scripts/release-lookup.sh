#!/bin/bash
# Looks up the latest stable release of a package from its registry, for the release check
# (weekly run). The registries answer exactly and for free, so no web search is needed for
# what they cover.
#
#   bash .claude/skills/manager/scripts/release-lookup.sh pypi <package>
#   bash .claude/skills/manager/scripts/release-lookup.sh npm <package>
#   bash .claude/skills/manager/scripts/release-lookup.sh github <owner>/<repo>
#
# Prints "<version><TAB><release date YYYY-MM-DD>", or "not found: <reason>" and exits 1.
# Anything else (base images, Python itself) is looked up on its own release page.
# Tests set RELEASE_LOOKUP_FIXTURES to a folder of saved answers instead of the network.

set -uo pipefail

registry="${1:-}" name="${2:-}"
grep -qE '^[A-Za-z0-9@][A-Za-z0-9._/@-]*$' <<<"$name" || { echo "not found: no valid package name given"; exit 1; }

fetch() { # <fixture name> <url>
  if [ -n "${RELEASE_LOOKUP_FIXTURES:-}" ]; then
    cat "$RELEASE_LOOKUP_FIXTURES/$1" 2>/dev/null
  else
    curl --silent --fail --max-time 20 "$2"
  fi
}
fixture_name() { tr '/@' '__' <<<"$registry-$name"; }

case "$registry" in
  pypi)
    answer=$(fetch "$(fixture_name).json" "https://pypi.org/pypi/$name/json")
    result=$(jq -r '
      .info.version as $v
      | ((.releases[$v] // .urls // []) | map(.upload_time_iso_8601 // .upload_time) | map(select(. != null)) | first) as $t
      | if $v and $t then "\($v)\t\($t[0:10])" else empty end
    ' <<<"$answer" 2>/dev/null) ;;
  npm)
    answer=$(fetch "$(fixture_name).json" "https://registry.npmjs.org/$name")
    result=$(jq -r '
      .["dist-tags"].latest as $v
      | .time[$v] as $t
      | if $v and $t then "\($v)\t\($t[0:10])" else empty end
    ' <<<"$answer" 2>/dev/null) ;;
  github)
    answer=$(fetch "$(fixture_name).json" "https://api.github.com/repos/$name/releases/latest")
    result=$(jq -r '
      if .tag_name and .published_at and (.prerelease | not) and (.draft | not)
      then "\(.tag_name | ltrimstr("v"))\t\(.published_at[0:10])" else empty end
    ' <<<"$answer" 2>/dev/null) ;;
  *)
    echo "not found: unknown registry '$registry' (use pypi, npm or github)"
    exit 1 ;;
esac

if [ -z "$result" ]; then
  echo "not found: $registry has no release answer for $name"
  exit 1
fi
echo "$result"
