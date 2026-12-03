#!/bin/bash
# Says which task branches the user has merged into main, for the orchestrator.
#
#   bash scripts/merged-tasks.sh <branch>...
#
# Prints one line per branch:
#   merged <branch>       its own commits reached main through the user's merge
#   not-merged <branch>   it has commits main does not hold yet
#   no-commits <branch>   it has no commits of its own (it points at a commit on main's own
#                         line), so there is nothing to merge: never a sign of "done"
#   missing <branch>      no such local branch
# "git branch --merged main" alone lists a branch with no commits as merged, which would
# mark a task done that stopped before its first commit.
# A squash or rebase merge rewrites the commits, so such a branch shows as not-merged; the
# orchestrator then goes by the user's word.

set -uo pipefail

[ "$#" -gt 0 ] || { echo "Usage: bash scripts/merged-tasks.sh <branch>..." >&2; exit 2; }

# main's own line: the commits made on main, without those that came in through a merge.
main_line=$(git rev-list --first-parent main) || exit 2

for branch in "$@"; do
  if ! tip=$(git rev-parse --verify --quiet "refs/heads/$branch^{commit}"); then
    echo "missing $branch"
  elif grep -qxF "$tip" <<<"$main_line"; then
    echo "no-commits $branch"
  elif git merge-base --is-ancestor "$tip" main; then
    echo "merged $branch"
  else
    echo "not-merged $branch"
  fi
done
