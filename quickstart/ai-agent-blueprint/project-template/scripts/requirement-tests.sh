#!/bin/bash
# Spec check: lists the tests named after each requirement in docs/prd.md.
#
#   bash scripts/requirement-tests.sh            every requirement in docs/prd.md
#   bash scripts/requirement-tests.sh R-01 R-03  only these (the ones a task covers)
#
# A test is named after the requirement it checks, with the id in its name in any common
# form: test_r01_root_answers_hello, "R-01 root answers hello", R01RootAnswersHello. The
# orchestrator reads the tests listed for each requirement and checks that they test what
# the PRD says. Test files are tracked or new files with "test" or "spec" in their path.
# Exit code 1 means a requirement has no test.

set -uo pipefail

prd_file="docs/prd.md"

if [ "$#" -gt 0 ]; then
  requirements=("$@")
else
  requirements=()
  while IFS= read -r id; do
    requirements+=("$id")
  done < <(grep -oE '^[[:space:]]*[-*][[:space:]]*R-[0-9]+' "$prd_file" 2>/dev/null | grep -oE 'R-[0-9]+' | sort -u)
fi
if [ "${#requirements[@]}" -eq 0 ]; then
  echo "No requirements found (numbered \"- R-01: ...\" in $prd_file)."
  exit 1
fi

test_files=$(git ls-files --cached --others --exclude-standard 2>/dev/null | grep -iE '(test|spec)' | grep -vE '^(docs|\.agent|\.claude)/' | grep -vxF scripts/requirement-tests.sh)

missing=0
for requirement in "${requirements[@]}"; do
  if ! grep -qE '^R-[0-9]+$' <<<"$requirement"; then
    echo "$requirement: not a requirement id (R-01)"
    missing=$((missing + 1))
    continue
  fi
  number="${requirement#R-}"
  number=$((10#$number))
  # r01, R-01, R_01, r1 after a non-letter, or R01 inside a camel-case name (testR01Root),
  # followed by something that is not a digit.
  name_pattern="(^|[^A-Za-z0-9])[Rr][-_]?0*${number}([^0-9]|$)|[a-z]R0*${number}([^0-9]|$)"
  found=""
  if [ -n "$test_files" ]; then
    found=$(tr '\n' '\0' <<<"$test_files" | xargs -0 grep -HnE -- "$name_pattern" 2>/dev/null)
  fi
  if [ -n "$found" ]; then
    echo "$requirement:"
    sed 's/^/  /' <<<"$found"
  else
    echo "$requirement: no test named after it"
    missing=$((missing + 1))
  fi
done

[ "$missing" -eq 0 ]
