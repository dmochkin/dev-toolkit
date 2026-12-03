#!/bin/bash
# Shared settings for the manager's scripts. Sourced, not run.
#
# The scripts do the manager's mechanical jobs, so they can be tested. The model keeps only
# the judgement: collecting and wording proposals, and answering questions.

toolkit_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd -P)"
# Managed projects are the folders next to dev-toolkit (~/Developer).
developer_dir="${MANAGER_DEVELOPER_DIR:-$(dirname "$toolkit_dir")}"
# Tests set MANAGER_TODAY to pin the date.
today="${MANAGER_TODAY:-$(date +%Y-%m-%d)}"
recommendations_dir="$toolkit_dir/management/recommendations"

# The rules files every project gets.
distributed_rules=(coding-style.md user-decisions.md)

# A run does not start above this usage (the higher of the 5-hour and weekly windows),
# so that it can finish.
MANAGER_START_LIMIT_PERCENT=70

# The commit trailer that records which recommendation item a commit applied.
ITEM_TRAILER="Manager-Item"
