#!/bin/bash
# Checks that main is protected on GitHub, before any work starts on the project.
#
#   bash scripts/check-branch-protection.sh          the agent loop's start: no remote is a stop
#   bash scripts/check-branch-protection.sh --setup  setup-project.sh: no remote yet is fine
#
# Protected means all four, from protection that binds the user too (agents work with the
# user's own git credentials, and the user is the repository's admin):
#   - changes reach main only through a pull request;
#   - force pushes are blocked;
#   - main cannot be deleted;
#   - the CI job "checks" (.github/workflows/checks.yml) must pass before a merge.
# Classic branch protection counts only with "Do not allow bypassing the above settings"
# (enforce_admins); a ruleset counts only when GitHub says the user can never bypass it.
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

# Rulesets that bind the user: GitHub says for each one whether the user can bypass it.
binding_rulesets='[]'
bypassable_rulesets=""
for ruleset_id in $(jq -r '[.[].ruleset_id // empty] | unique | .[]' <<<"$rules" 2>/dev/null); do
  if ! ruleset=$(gh api "repos/$repository/rulesets/$ruleset_id" 2>&1); then
    refuse "could not read ruleset $ruleset_id of $repository. gh said: $ruleset"
  fi
  if [ "$(jq -r '.current_user_can_bypass // "unknown"' <<<"$ruleset" 2>/dev/null)" = never ]; then
    binding_rulesets=$(jq -c --argjson id "$ruleset_id" '. + [$id]' <<<"$binding_rulesets")
  else
    bypassable_rulesets="$bypassable_rulesets $(jq -r '.name // "?"' <<<"$ruleset" 2>/dev/null) ($ruleset_id)"
  fi
done

missing=$(jq -rn --argjson rules "$rules" --argjson classic "$classic" --argjson binding "$binding_rulesets" '
  ($rules | map(select(.ruleset_id as $id | $binding | index($id)))) as $bound
  | ($bound | map(.type)) as $types
  | (($classic | length > 0) and ($classic.enforce_admins.enabled // false)) as $classic_binds
  | (if $classic_binds then $classic else {} end) as $c
  | ([ $bound[] | select(.type == "required_status_checks")
       | .parameters.required_status_checks[]?.context ]
     + ($c.required_status_checks.contexts // [])
     + [ $c.required_status_checks.checks[]?.context ]) as $required_checks
  | [ (if ($types | index("pull_request")) or ($c.required_pull_request_reviews != null)
       then empty else "changes must go through a pull request" end),
      (if ($types | index("non_fast_forward"))
          or ($classic_binds and (($c.allow_force_pushes.enabled // false) | not))
       then empty else "force pushes must be blocked" end),
      (if ($types | index("deletion"))
          or ($classic_binds and (($c.allow_deletions.enabled // false) | not))
       then empty else "main must not be deletable" end),
      (if ($required_checks | index("checks"))
       then empty else "the \"checks\" job must be a required status check" end) ]
  | join("; ")' 2>/dev/null) || refuse "could not understand GitHub's answer for $repository."

if [ -n "$missing" ]; then
  notes=""
  if [ "$(jq -r 'length > 0 and ((.enforce_admins.enabled // false) | not)' <<<"$classic")" = true ]; then
    notes="$notes Classic protection does not count while admins can bypass it: turn on \"Do not allow bypassing the above settings\"."
  fi
  if [ -n "$bypassable_rulesets" ]; then
    notes="$notes These rulesets do not count, because you can bypass them:$bypassable_rulesets. Remove yourself (and your roles) from their bypass list."
  fi
  refuse "main in $repository is not protected enough: $missing.$notes"
fi
echo "Branch protection: main in $repository is protected for everyone, admins included (pull requests only, the checks job required, no force pushes, no deletion)."
