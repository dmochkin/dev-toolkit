#!/bin/bash
# Puts dev-toolkit on the branch this run commits to. Never more than one manager branch is
# open: rules reach projects only from main, so a second branch would pile up and conflict.
#
#   bash .claude/skills/manager/scripts/start-branch.sh
#
# 1. Stops if the working tree has uncommitted changes (they are the user's work).
# 2. Updates main with --ff-only when there is a remote, so merged pull requests count.
# 3. One manager/* branch not merged into main: reuses it (its pull request is still open).
#    More than one: stops. None: creates manager/YYYY-MM-DD from main.
# Prints "branch: <name> (...)" and exits 0, or "stop: <reason>" and exits 1.

set -uo pipefail
source "$(dirname "$0")/lib.sh"
cd "$toolkit_dir" || exit 1

if [ -n "$(git status --porcelain)" ]; then
  echo "stop: dev-toolkit has uncommitted changes. They are the user's work; a run never mixes with them."
  exit 1
fi

if ! git checkout --quiet main 2>/dev/null; then
  echo "stop: could not check out main."
  exit 1
fi
if git remote get-url origin >/dev/null 2>&1; then
  if ! git pull --quiet --ff-only origin main 2>/dev/null; then
    echo "stop: main could not be updated with --ff-only (no network, or local main has diverged). Only the user fixes main."
    exit 1
  fi
fi

open_branches=$(git branch --list 'manager/*' --no-merged main --format='%(refname:short)')
open_count=$(grep -c . <<<"$open_branches")

if [ "$open_count" -gt 1 ]; then
  echo "stop: more than one manager branch is not merged into main: $(tr '\n' ' ' <<<"$open_branches")Merge or delete all but one. A branch whose pull request was squash-merged or closed counts as open until its local copy is deleted."
  exit 1
fi

if [ "$open_count" -eq 1 ]; then
  git checkout --quiet "$open_branches" || { echo "stop: could not check out $open_branches."; exit 1; }
  echo "branch: $open_branches (reused: its pull request is not merged yet)"
  exit 0
fi

branch="manager/$today"
if git show-ref --verify --quiet "refs/heads/$branch"; then
  # Merged already (it is not open), for example a rerun on the same day: bring it up to main.
  git checkout --quiet "$branch" && git merge --quiet --ff-only main \
    || { echo "stop: could not bring $branch up to main."; exit 1; }
  echo "branch: $branch (reused: merged, now up to date with main)"
  exit 0
fi
git checkout --quiet -b "$branch" main || { echo "stop: could not create $branch."; exit 1; }
echo "branch: $branch (new, from main)"
