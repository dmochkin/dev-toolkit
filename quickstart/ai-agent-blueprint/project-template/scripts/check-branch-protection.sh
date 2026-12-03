#!/bin/bash
# Checks that main is protected on GitHub, before any work starts on the project.
#
#   bash scripts/check-branch-protection.sh          the agent loop's start: no remote is a stop
#   bash scripts/check-branch-protection.sh --setup  setup-project.sh: no remote yet is fine
#
# Protected means all three: changes reach main only through a pull request, force pushes
# are blocked, and main cannot be deleted. Classic branch protection and rulesets both count.
# It only reads (GET requests through gh); it changes nothing on GitHub.
# Exit code 1 means work must not start; the message says what is missing.

set -uo pipefail

branch="main"
mode="${1:-}"

refuse() {
  echo "Branch protection: $1" >&2
  echo "Set it up on GitHub (Settings > Branches or Rules), then start again." >&2
  exit 1
}

# The fetch URL: the push URL is no_push on purpose (setup-project.sh).
remote_url=$(git config --get remote.origin.url 2>/dev/null)
if [ -z "$remote_url" ]; then
  if [ "$mode" = "--setup" ]; then
    echo "Branch protection: not checked yet, the repository has no remote. The agent loop checks it before the first task."
    exit 0
  fi
  refuse "the repository has no remote (origin), so main cannot be protected. Add it with: git remote set-url origin <url>"
fi

# owner/name from https://github.com/owner/name(.git), git@github.com:owner/name(.git)
# or ssh://git@github.com/owner/name(.git).
repository=$(sed -nE 's#^(https://|ssh://git@|git@)github\.com[:/]([^/]+/[^/]+)$#\2#p' <<<"$remote_url")
repository="${repository%.git}"
[ -n "$repository" ] || refuse "origin ($remote_url) is not a GitHub repository, so its protection cannot be read."

command -v gh >/dev/null 2>&1 || refuse "gh (GitHub CLI) is not installed, so the protection of main cannot be read. The user installs it and runs gh auth login."
gh auth status >/dev/null 2>&1 || refuse "gh is not logged in, so the protection of main cannot be read. The user runs gh auth login."

# Rulesets: the rules that apply to main, from every active ruleset ([] when none).
if ! rules=$(gh api "repos/$repository/rules/branches/$branch" 2>&1); then
  refuse "could not read the rules for $branch in $repository. gh said: $rules"
fi
# Classic protection: HTTP 404 means main has none.
if ! classic=$(gh api "repos/$repository/branches/$branch/protection" 2>&1); then
  case "$classic" in
    *"Branch not protected"*|*"HTTP 404"*) classic='{}' ;;
    *) refuse "could not read the protection of $branch in $repository. gh said: $classic" ;;
  esac
fi

missing=$(jq -rn --argjson rules "$rules" --argjson classic "$classic" '
  ($rules | map(.type)) as $types
  | ($classic | length > 0) as $has_classic
  | [ (if ($types | index("pull_request")) or ($classic.required_pull_request_reviews != null)
       then empty else "changes must go through a pull request" end),
      (if ($types | index("non_fast_forward"))
          or ($has_classic and (($classic.allow_force_pushes.enabled // false) | not))
       then empty else "force pushes must be blocked" end),
      (if ($types | index("deletion"))
          or ($has_classic and (($classic.allow_deletions.enabled // false) | not))
       then empty else "main must not be deletable" end) ]
  | join("; ")' 2>/dev/null) || refuse "could not understand GitHub's answer for $repository."

[ -z "$missing" ] || refuse "main in $repository is not protected enough: $missing."
echo "Branch protection: main in $repository is protected (pull requests only, no force pushes, no deletion)."
