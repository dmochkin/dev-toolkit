#!/bin/bash
# Reads the pinned versions of projects, for the stack list (daily run).
#
#   bash .claude/skills/manager/scripts/pin-check.sh <project name>...
#
# Pin files: requirements*.txt, pyproject.toml, Dockerfile* (FROM lines), compose.yaml and
# the other compose file names (image: lines), package.json. Prints one tab-separated line
# per pinned item:
#   <project>  <file>  <item>  <version or ->  <exact | not exact>
# "not exact" is a range or a moving tag (UD-02): python:3.15-slim, ruff>=0.17, ^18.3.1,
# postgres:latest, or no version at all. An image pinned by digest (@sha256:...) is exact.
# An image tag needs three numbers (3.15.2-slim) to count as exact, because two
# (python:3.15-slim) usually move. Some images release with two (postgres:17.2): the
# manager checks a "not exact" image before it raises an item.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

[ "$#" -gt 0 ] || { echo "Usage: pin-check.sh <project name>..." >&2; exit 2; }

report() { printf '%s\t%s\t%s\t%s\t%s\n' "$project" "$1" "$2" "$3" "$4"; }

# One Python requirement, such as "ruff==0.17.6" or "requests[socks]>=2; python_version>'3'".
python_requirement() {
  local file="$1" requirement="$2" name version
  requirement="${requirement%%;*}"
  requirement="${requirement// /}"
  name=$(grep -oE '^[A-Za-z0-9][A-Za-z0-9._-]*' <<<"$requirement")
  [ -n "$name" ] || return 0
  if grep -qE '^[A-Za-z0-9._-]+(\[[^]]*\])?===?[0-9][0-9A-Za-z.+!-]*$' <<<"$requirement"; then
    version=$(sed -E 's/^[^=]*===?//' <<<"$requirement")
    report "$file" "$name" "$version" exact
  else
    version=$(sed -E 's/^[A-Za-z0-9._-]+(\[[^]]*\])?//' <<<"$requirement")
    report "$file" "$name" "${version:--}" "not exact"
  fi
}

# One image reference, such as "python:3.15.2-slim", "postgres" or "x@sha256:...".
image_reference() {
  local file="$1" image="$2" name tag
  case "$image" in
    *@sha256:*) report "$file" "${image%%@*}" "${image#*@}" exact; return ;;
  esac
  name="$image"; tag=""
  # A ":" after the last "/" starts the tag (a ":" before it is a registry port).
  if [[ "${image##*/}" == *:* ]]; then
    tag="${image##*:}"
    name="${image%:*}"
  fi
  if grep -qE '^v?[0-9]+\.[0-9]+\.[0-9]+' <<<"$tag"; then
    report "$file" "$name" "$tag" exact
  else
    report "$file" "$name" "${tag:--}" "not exact"
  fi
}

for project in "$@"; do
  project_dir="$developer_dir/$project"
  [ -d "$project_dir" ] || { echo "skipped: $project: no such folder" >&2; continue; }

  for file in "$project_dir"/requirements*.txt; do
    [ -f "$file" ] || continue
    while IFS= read -r line; do
      line="${line%%#*}"
      line="$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$line")"
      case "$line" in ""|-*) continue ;; esac
      python_requirement "$(basename "$file")" "$line"
    done < "$file"
  done

  if [ -f "$project_dir/pyproject.toml" ]; then
    # Quoted requirement strings in dependency lists: "dependencies" and "requires" anywhere,
    # and every list in [project.optional-dependencies] and [dependency-groups].
    awk '
      /^[[:space:]]*\[/ && !/=/ { table = $0; gsub(/[][[:space:]]/, "", table); next }
      /^[[:space:]]*[A-Za-z0-9_-]+[[:space:]]*=[[:space:]]*\[/ {
        key = $0; sub(/^[[:space:]]*/, "", key); sub(/[[:space:]]*=.*/, "", key)
        if (key == "dependencies" || key == "requires" \
            || table == "project.optional-dependencies" || table == "dependency-groups") inside = 1
      }
      inside { print }
      inside && /\]/ { inside = 0 }
    ' "$project_dir/pyproject.toml" \
      | grep -oE '"[A-Za-z0-9][A-Za-z0-9._-]*(\[[^]]*\])?[[:space:]]*([=<>!~]=?=?[^"]*)?"' \
      | tr -d '"' \
      | while IFS= read -r requirement; do
          python_requirement pyproject.toml "$requirement"
        done
  fi

  for file in "$project_dir"/Dockerfile*; do
    [ -f "$file" ] || continue
    stages=$(grep -iE '^[[:space:]]*FROM[[:space:]]' "$file" | grep -ioE '[[:space:]]AS[[:space:]]+[^[:space:]]+' | awk '{ print $2 }')
    grep -iE '^[[:space:]]*FROM[[:space:]]' "$file" | while read -r _ first second _; do
      image="$first"
      case "$first" in --platform=*) image="$second" ;; esac
      [ "$image" = scratch ] && continue
      grep -qxF -- "$image" <<<"$stages" && continue
      image_reference "$(basename "$file")" "$image"
    done
  done

  for name in compose.yaml compose.yml docker-compose.yaml docker-compose.yml; do
    file="$project_dir/$name"
    [ -f "$file" ] || continue
    sed -nE 's/^[[:space:]]*image:[[:space:]]*["'"'"']?([^"'"'"'[:space:]#]+).*/\1/p' "$file" \
      | while IFS= read -r image; do image_reference "$name" "$image"; done
  done

  if [ -f "$project_dir/package.json" ]; then
    jq -r '
      [.dependencies, .devDependencies, .optionalDependencies]
      | map(select(type == "object") | to_entries[]) | .[]
      | "\(.key)\t\(.value)"
    ' "$project_dir/package.json" 2>/dev/null | while IFS=$'\t' read -r name version; do
      if grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' <<<"$version"; then
        report package.json "$name" "$version" exact
      else
        report package.json "$name" "$version" "not exact"
      fi
    done
  fi
done
