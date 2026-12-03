#!/bin/bash
# Prints the code changes for review, WITHOUT commit messages.
# The reviewer must understand the code from the code alone.
#
#   bash scripts/review-diff.sh          changes on this branch since it left main
#   bash scripts/review-diff.sh <base>   changes since another branch or commit
#
# Documentation, plans and agent files are left out: the reviewer judges code and tests only.

set -euo pipefail

base_ref="${1:-main}"
base_commit=$(git merge-base "$base_ref" HEAD)

left_out=(
  ':(exclude)docs'
  ':(exclude).agent'
  ':(exclude).claude'
  ':(exclude)README.md'
  ':(exclude)CLAUDE.md'
)

# Files that check the code, and the kit's own files. A change to any of them is always a
# finding (see the reviewer rules), so they are named here even though the kit files' content
# stays left out below.
checks_and_kit_files=(
  scripts/check.sh scripts/scan-secrets.sh scripts/requirement-tests.sh scripts/check-branch-protection.sh
  scripts/review-diff.sh .github/workflows .githooks .claude CLAUDE.md .mcp.json
)
changed_checks=$(git diff --name-only "$base_commit" HEAD -- "${checks_and_kit_files[@]}")
if [ -n "$changed_checks" ]; then
  echo "## Changes to the checks (always a finding)"
  echo "$changed_checks"
  echo
fi

echo "## Files changed"
git diff --stat "$base_commit" HEAD -- . "${left_out[@]}"
echo
echo "## Changes"
git diff "$base_commit" HEAD -- . "${left_out[@]}"
