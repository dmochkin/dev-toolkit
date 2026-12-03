#!/bin/bash
# Reads the pinned versions of projects, for the stack list (daily run).
#
#   bash .claude/skills/manager/scripts/pin-check.sh <project name>...
#
# Pin files, in the project folder and one folder down (frontend/, backend/, ...):
#   requirements*.txt (hash-pinned lockfiles too), pyproject.toml (PEP 621 lists and Poetry
#   tables), Dockerfile* (FROM lines, and pip, apt-get and apk installs in RUN lines),
#   compose.yaml and the other compose file names (image: lines), package.json, pom.xml,
#   build.gradle and build.gradle.kts.
# Prints one tab-separated line per pinned item:
#   <project>  <file>  <item>  <version or ->  <exact | not exact | managed>
# and one line per file, so silence never reads as "all pinned":
#   <project>  <file>  -  -  read          a pin file this script read
#   <project>  <file>  -  -  not read      a pin file of a kind it cannot read (go.mod,
#                                          Cargo.toml, Pipfile, ...): the manager reads it
#                                          or raises a question
# "not exact" is a range or a moving tag (UD-02): python:3.15-slim, ruff>=0.17, ^18.3.1,
# postgres:latest, 1.+, or no version at all. An image pinned by digest (@sha256:...) is
# exact. An image tag needs three numbers (3.15.2-slim) to count as exact, because two
# (python:3.15-slim) usually move. Some images release with two (postgres:17.2): the
# manager checks a "not exact" image before it raises an item.
# "managed" is a Maven or Gradle dependency with no version of its own: its parent or BOM
# sets it, and that line is checked instead.

set -uo pipefail
source "$(dirname "$0")/lib.sh"

[ "$#" -gt 0 ] || { echo "Usage: pin-check.sh <project name>..." >&2; exit 2; }

report() { printf '%s\t%s\t%s\t%s\t%s\n' "$project" "$1" "$2" "$3" "$4"; }

# Succeeds for an exact version: three numbers, with an optional pre-release or build part.
is_exact_version() { grep -qE '^v?[0-9]+\.[0-9]+\.[0-9]+([-.+][0-9A-Za-z.+-]*)?$' <<<"$1"; }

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

# A system package with an optional "=version" (apt-get, apk).
system_package() {
  local file="$1" package="$2"
  case "$package" in
    *=*) report "$file" "${package%%=*}" "${package#*=}" exact ;;
    *) report "$file" "$package" - "not exact" ;;
  esac
}

read_requirements() {
  local path="$1" file="$2" line
  # A line ending in "\" goes on: a hash-pinned lockfile puts --hash options there.
  sed -e ':join' -e '/\\$/{N;s/\\\n/ /;b join' -e '}' "$path" | while IFS= read -r line; do
    line="${line%%#*}"
    line="${line%%--hash*}"
    line="$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$line")"
    case "$line" in ""|-*) continue ;; esac
    python_requirement "$file" "$line"
  done
}

read_pyproject() {
  local path="$1" file="$2"
  # PEP 621: quoted requirement strings in "dependencies" and "requires" anywhere, and every
  # list in [project.optional-dependencies] and [dependency-groups].
  awk '
    /^[[:space:]]*\[/ && !/=/ { table = $0; gsub(/[][[:space:]]/, "", table); next }
    table ~ /^tool\.poetry/ { next }
    /^[[:space:]]*[A-Za-z0-9_-]+[[:space:]]*=[[:space:]]*\[/ {
      key = $0; sub(/^[[:space:]]*/, "", key); sub(/[[:space:]]*=.*/, "", key)
      if (key == "dependencies" || key == "requires" \
          || table == "project.optional-dependencies" || table == "dependency-groups") inside = 1
    }
    inside { print }
    inside && /\]/ { inside = 0 }
  ' "$path" \
    | grep -oE '"[A-Za-z0-9][A-Za-z0-9._-]*(\[[^]]*\])?[[:space:]]*([=<>!~]=?=?[^"]*)?"' \
    | tr -d '"' \
    | while IFS= read -r requirement; do
        python_requirement "$file" "$requirement"
      done
  # Poetry: name = "version" or name = { version = "..." } in its dependency tables.
  awk '
    /^[[:space:]]*\[/ { table = $0; gsub(/[][[:space:]]/, "", table); next }
    table == "tool.poetry.dependencies" || table == "tool.poetry.dev-dependencies" \
      || table ~ /^tool\.poetry\.group\.[^.]+\.dependencies$/ {
      if (!match($0, /^[[:space:]]*[A-Za-z0-9][A-Za-z0-9._-]*[[:space:]]*=/)) next
      name = $0; sub(/^[[:space:]]*/, "", name); sub(/[[:space:]]*=.*/, "", name)
      value = $0; sub(/^[^=]*=[[:space:]]*/, "", value)
      if (value ~ /^\{/) {
        if (match(value, /version[[:space:]]*=[[:space:]]*"[^"]*"/)) {
          value = substr(value, RSTART, RLENGTH); sub(/^[^"]*"/, "", value); sub(/"$/, "", value)
        } else value = "-"
      } else { gsub(/^"|"[[:space:]]*(#.*)?$/, "", value) }
      print name "\t" value
    }
  ' "$path" | while IFS=$'\t' read -r name version; do
    if is_exact_version "${version#==}"; then
      report "$file" "$name" "${version#==}" exact
    else
      report "$file" "$name" "${version:--}" "not exact"
    fi
  done
}

read_dockerfile() {
  local path="$1" file="$2" stages instruction words word installer skip
  stages=$(grep -iE '^[[:space:]]*FROM[[:space:]]' "$path" | grep -ioE '[[:space:]]AS[[:space:]]+[^[:space:]]+' | awk '{ print $2 }')
  grep -iE '^[[:space:]]*FROM[[:space:]]' "$path" | while read -r _ first second _; do
    image="$first"
    case "$first" in --platform=*) image="$second" ;; esac
    [ "$image" = scratch ] && continue
    grep -qxF -- "$image" <<<"$stages" && continue
    image_reference "$file" "$image"
  done
  # RUN lines, joined across "\", split at && and ;, for pip, apt-get/apt and apk installs.
  sed -e ':join' -e '/\\$/{N;s/\\\n/ /;b join' -e '}' "$path" \
    | grep -iE '^[[:space:]]*RUN[[:space:]]' | sed -E 's/^[[:space:]]*RUN[[:space:]]+//I; s/&&|;/\n/g' \
    | while IFS= read -r instruction; do
        read -ra words <<<"$instruction"
        installer=""
        skip=0
        for word in "${words[@]}"; do
          if [ -z "$installer" ]; then
            case "$word" in
              pip|pip3) installer=pip-wait ;;
              apt-get|apt) installer=apt-wait ;;
              apk) installer=apk-wait ;;
            esac
            continue
          fi
          case "$installer:$word" in
            pip-wait:install) installer=pip; continue ;;
            apt-wait:install) installer=apt; continue ;;
            apk-wait:add) installer=apk; continue ;;
            *-wait:*) continue ;;
          esac
          if [ "$skip" = 1 ]; then skip=0; continue; fi
          case "$word" in
            -r|-c|--requirement|--constraint|-t|--target|--index-url|-i|--extra-index-url) skip=1; continue ;;
            -*|.|./*|/*) continue ;;
          esac
          word="${word//\"/}"; word="${word//\'/}"
          case "$installer" in
            pip) python_requirement "$file" "$word" ;;
            apt|apk) system_package "$file" "$word" ;;
          esac
        done
      done
}

read_compose() {
  local path="$1" file="$2"
  sed -nE 's/^[[:space:]]*image:[[:space:]]*["'"'"']?([^"'"'"'[:space:]#]+).*/\1/p' "$path" \
    | while IFS= read -r image; do image_reference "$file" "$image"; done
}

read_package_json() {
  local path="$1" file="$2"
  jq -r '
    [.dependencies, .devDependencies, .optionalDependencies]
    | map(select(type == "object") | to_entries[]) | .[]
    | "\(.key)\t\(.value)"
  ' "$path" 2>/dev/null | while IFS=$'\t' read -r name version; do
    if grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' <<<"$version"; then
      report "$file" "$name" "$version" exact
    else
      report "$file" "$name" "$version" "not exact"
    fi
  done
}

read_pom() {
  local path="$1" file="$2"
  # <parent>, <dependency> and <plugin> blocks: groupId:artifactId and version. A version
  # like ${spring.version} is looked up in <properties>.
  awk '
    function value(tag,   v) { v = $0; sub(".*<" tag ">", "", v); sub("</" tag ">.*", "", v); return v }
    /<properties>/ { in_properties = 1 }
    /<\/properties>/ { in_properties = 0 }
    in_properties && match($0, /<[A-Za-z0-9._-]+>[^<]*<\//) {
      key = $0; sub(/^[^<]*</, "", key); sub(/>.*/, "", key)
      property[key] = value(key)
    }
    /<(parent|dependency|plugin)>/ { inside = 1; group = ""; artifact = ""; version = "" }
    inside && /<groupId>/ { group = value("groupId") }
    inside && /<artifactId>/ { artifact = value("artifactId") }
    inside && /<version>/ { version = value("version") }
    inside && /<\/(parent|dependency|plugin)>/ {
      inside = 0
      items[++n] = group ":" artifact "\t" version
    }
    END {
      for (i = 1; i <= n; i++) {
        split(items[i], part, "\t"); v = part[2]
        if (match(v, /^\$\{[^}]+\}$/)) { key = substr(v, 3, length(v) - 3); if (key in property) v = property[key] }
        print part[1] "\t" v
      }
    }
  ' "$path" | while IFS=$'\t' read -r name version; do
    if [ -z "$version" ]; then
      report "$file" "$name" - managed
    elif is_exact_version "$version" && ! grep -q SNAPSHOT <<<"$version"; then
      report "$file" "$name" "$version" exact
    else
      report "$file" "$name" "$version" "not exact"
    fi
  done
}

read_gradle() {
  local path="$1" file="$2"
  # "group:artifact:version" strings, and plugins: id("x") version "1.2.3".
  grep -oE '["'"'"'][A-Za-z0-9._-]+:[A-Za-z0-9._-]+(:[^"'"'"'@[:space:]]*)?["'"'"']' "$path" | tr -d "\"'" \
    | while IFS= read -r coordinate; do
        name="${coordinate%:*}"; version="${coordinate##*:}"
        if [ "$(tr -cd ':' <<<"$coordinate" | wc -c | tr -d ' ')" -lt 2 ]; then
          report "$file" "$coordinate" - managed
        elif is_exact_version "$version" && ! grep -q SNAPSHOT <<<"$version"; then
          report "$file" "$name" "$version" exact
        else
          report "$file" "$name" "${version:--}" "not exact"
        fi
      done
  sed -nE 's/.*id[[:space:](]+["'"'"']([^"'"'"']+)["'"'"'][)[:space:]]*version[[:space:](]+["'"'"']([^"'"'"']+)["'"'"'].*/\1\t\2/p' "$path" \
    | while IFS=$'\t' read -r name version; do
        if is_exact_version "$version"; then report "$file" "$name" "$version" exact
        else report "$file" "$name" "$version" "not exact"; fi
      done
}

# Pin files of kinds this script does not read; listed so they are not mistaken for none.
unread_kinds='go.mod Cargo.toml Gemfile Pipfile composer.json setup.py setup.cfg environment.yml mix.exs pubspec.yaml'

for project in "$@"; do
  project_dir="$developer_dir/$project"
  [ -d "$project_dir" ] || { echo "skipped: $project: no such folder" >&2; continue; }

  # The project folder, then each folder one level down (not hidden, not dependencies).
  folders=("$project_dir")
  for folder in "$project_dir"/*/; do
    folder="${folder%/}"
    case "$(basename "$folder")" in node_modules|vendor|venv|target|build|dist) continue ;; esac
    [ -d "$folder" ] && folders+=("$folder")
  done

  for folder in "${folders[@]}"; do
    prefix="${folder#"$project_dir"}"; prefix="${prefix#/}"; [ -n "$prefix" ] && prefix="$prefix/"
    for path in "$folder"/*; do
      [ -f "$path" ] || continue
      name=$(basename "$path")
      file="$prefix$name"
      case "$name" in
        requirements*.txt) report "$file" - - read; read_requirements "$path" "$file" ;;
        pyproject.toml) report "$file" - - read; read_pyproject "$path" "$file" ;;
        Dockerfile*) report "$file" - - read; read_dockerfile "$path" "$file" ;;
        compose.yaml|compose.yml|docker-compose.yaml|docker-compose.yml) report "$file" - - read; read_compose "$path" "$file" ;;
        package.json) report "$file" - - read; read_package_json "$path" "$file" ;;
        pom.xml) report "$file" - - read; read_pom "$path" "$file" ;;
        build.gradle|build.gradle.kts) report "$file" - - read; read_gradle "$path" "$file" ;;
        *) for kind in $unread_kinds; do
             [ "$name" = "$kind" ] && report "$file" - - "not read"
           done ;;
      esac
    done
  done
done
