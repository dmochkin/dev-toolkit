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

echo "## Files changed"
git diff --stat "$base_commit" HEAD -- . "${left_out[@]}"
echo
echo "## Changes"
git diff "$base_commit" HEAD -- . "${left_out[@]}"
