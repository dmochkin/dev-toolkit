#!/bin/bash
# Spec check: lists the tests named after each requirement in docs/prd.md.
#
#   bash scripts/requirement-tests.sh            every requirement in docs/prd.md
#   bash scripts/requirement-tests.sh R-01 R-03  only these (the ones a task covers)
#
# A test is named after the requirement it checks. The id counts only where a test is
# declared, with two digits (R-01, r01, R01, R_01; never a bare r1):
#   - in the test's name: def test_r01_root(), func TestR01Root(, void testR01Root(,
#     fn r01_root(, class TestR01Root;
#   - in its display name: it("R-01 root answers"), test('R-01 ...'), describe(...),
#     @DisplayName("R-01 ..."), t.Run("R-01 ...").
# A variable (r1 = ...) or a comment (# R-02 todo) is not a test. The orchestrator reads the
# tests listed for each requirement and checks that they test what the PRD says.
# Test files are tracked or new files in a tests/, test/, spec/ or __tests__/ folder, or
# named like a test (test_x.py, x_test.go, XTest.java, x.test.ts, x.spec.js, XSpec.kt).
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

test_file_pattern='(^|/)(tests?|specs?|__tests__)/|(^|/)test_[^/]+$|_test\.[^/]+$|[A-Za-z0-9](Test|Tests|Spec)\.[^/]+$|\.(test|spec)\.[^/]+$'
test_files=$(git ls-files --cached --others --exclude-standard 2>/dev/null | grep -E "$test_file_pattern" | grep -vE '^(docs|\.agent|\.claude)/' | grep -vxF scripts/requirement-tests.sh)

missing=0
for requirement in "${requirements[@]}"; do
  if ! grep -qE '^R-[0-9]+$' <<<"$requirement"; then
    echo "$requirement: not a requirement id (R-01)"
    missing=$((missing + 1))
    continue
  fi
  number="${requirement#R-}"
  digits=$(printf '%02d' "$((10#$number))")
  declaration='(def|func|fn|void|fun|class|sub)[[:space:]]+'
  # In a test's name: test_r01_x, r01_x, test_R_01 (after "_" or at the start), or
  # testR01X / TestR01X (camel case: a capital R after a small letter).
  in_name="${declaration}([A-Za-z0-9_]*_)?[Rr]_?${digits}([^0-9]|$)|${declaration}[A-Za-z0-9_]*[a-z]R_?${digits}([^0-9]|$)"
  # In a display name: the first string given to a test function.
  quote='["'"'"'`]'
  not_quote='[^"'"'"'`]'
  in_display_name="(^|[^A-Za-z0-9_])(it|test|describe|context|Run|DisplayName|Test)[[:space:]]*\\([[:space:]]*${quote}(${not_quote}*[^A-Za-z0-9])?[Rr][-_]?${digits}([^0-9]|$)"
  name_pattern="${in_name}|${in_display_name}"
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
