#!/bin/bash
# Looks up the latest stable release of a package from its registry, for the release check
# (weekly run). The registries answer exactly and for free, so no web search is needed for
# what they cover.
#
#   bash .claude/skills/manager/scripts/release-lookup.sh pypi <package>
#   bash .claude/skills/manager/scripts/release-lookup.sh npm <package>
#   bash .claude/skills/manager/scripts/release-lookup.sh github <owner>/<repo>
#   bash .claude/skills/manager/scripts/release-lookup.sh endoflife <product> [<cycle>]
#   bash .claude/skills/manager/scripts/release-lookup.sh docker <image> [<variant>]
#
# Prints "<version><TAB><release date YYYY-MM-DD>", or "not found: <reason>" and exits 1.
#
# endoflife: languages, runtimes and databases (python, nodejs, postgresql, ...) from
#   endoflife.date. With a cycle (3.14), the latest patch of that cycle, which is how a
#   security patch for the version in use is found; without one, the newest cycle.
# docker: a base image on Docker Hub (python, or <namespace>/<image>). The newest version tag,
#   with the variant if given (slim -> 3.15.2-slim); pre-releases (3.16.0a2, -rc) are skipped.
#   Images are rebuilt often, so the date is when the tag was last pushed, not when that
#   version came out: take the release date from endoflife when the product is listed there.
# Anything none of these cover is looked up on its own release page.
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
qualifier="${3:-}"
grep -qE '^[a-z0-9][a-z0-9.-]*$|^$' <<<"$qualifier" || { echo "not found: no valid cycle or variant given"; exit 1; }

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
  endoflife)
    answer=$(fetch "$(fixture_name).json" "https://endoflife.date/api/$name.json")
    result=$(jq -r --arg cycle "$qualifier" '
      map(select(.latest != null and ($cycle == "" or (.cycle | tostring) == $cycle)))
      | first
      | if . and .latestReleaseDate then "\(.latest)\t\(.latestReleaseDate[0:10])" else empty end
    ' <<<"$answer" 2>/dev/null) ;;
  docker)
    case "$name" in
      */*) namespace="${name%%/*}" repository="${name#*/}" ;;
      *) namespace=library repository="$name" ;;
    esac
    answer=$(fetch "$(fixture_name).json" "https://hub.docker.com/v2/namespaces/$namespace/repositories/$repository/tags?page_size=100&ordering=last_updated")
    result=$(jq -r --arg variant "$qualifier" '
      (if $variant == "" then "" else "-" + $variant end) as $suffix
      | [.results[]
         | select(.tag_status != "inactive")
         | select(.name | test("^[0-9]+(\\.[0-9]+)*" + ($suffix | gsub("\\."; "\\.")) + "$"))
         | . + {numbers: (.name | split("-")[0] | split(".") | map(tonumber))}]
      | max_by(.numbers)
      | if . then "\(.numbers | map(tostring) | join("."))\t\((.tag_last_pushed // .last_updated)[0:10])" else empty end
    ' <<<"$answer" 2>/dev/null) ;;
  *)
    echo "not found: unknown registry '$registry' (use pypi, npm, github, endoflife or docker)"
    exit 1 ;;
esac

if [ -z "$result" ]; then
  echo "not found: $registry has no release answer for $name"
  exit 1
fi
echo "$result"
