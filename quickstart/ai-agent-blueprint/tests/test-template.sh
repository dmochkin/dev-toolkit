#!/bin/bash
# Tests for the project template: setup script, pre-commit hook, secret scan,
# review diff and reviewer guard. Works in a throwaway folder.
#
#   bash quickstart/ai-agent-blueprint/tests/test-template.sh   (from dev-toolkit)

template="$(cd "$(dirname "$0")/../project-template" && pwd)"
work_folder="$(mktemp -d)"
trap 'rm -rf "$work_folder"' EXIT
project="$work_folder/project"

# The tests never read your own git settings, and need no git identity of yours.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid

passed=0
failed=0

check() {
  local description="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    echo "FAIL: $description (expected '$expected', got '$actual')"
  fi
}

exists() { [ -e "$project/$1" ] && echo yes || echo no; }

# Tries a commit and prints "committed" or "refused".
try_commit() {
  git -C "$project" add -A >/dev/null 2>&1
  if git -C "$project" commit --quiet -m "$1" >/dev/null 2>&1; then echo committed; else echo refused; fi
}

set_check_result() { # pass | fail
  if [ "$1" = pass ]; then
    printf '#!/bin/bash\necho checks passed\n' > "$project/scripts/check.sh"
  else
    printf '#!/bin/bash\necho a test failed >&2\nexit 1\n' > "$project/scripts/check.sh"
  fi
}

commit_count() { git -C "$1" rev-list --count HEAD 2>/dev/null || echo 0; }

echo "== setup script"
bash "$template/setup-project.sh" "$project" >/dev/null
check "CLAUDE.md copied" yes "$(exists CLAUDE.md)"
check "first commit made" 1 "$(commit_count "$project")"
check "first commit is on main" main "$(git -C "$project" branch --show-current)"
check "first commit holds the kit files" yes "$(git -C "$project" ls-files --error-unmatch CLAUDE.md scripts/check.sh .gitignore >/dev/null 2>&1 && echo yes || echo no)"
check "first commit leaves .agent out" "" "$(git -C "$project" ls-files .agent)"
check "first commit leaves the runbook out" "" "$(git -C "$project" ls-files docs/runbook.md)"
check "first commit leaves the tree clean" "" "$(git -C "$project" status --porcelain)"
check "agents copied" yes "$(exists .claude/agents/reviewer.md)"
check "project settings created" yes "$(exists .claude/settings.json)"
check "setup script not copied" no "$(exists setup-project.sh)"
check "gitignore template not copied" no "$(exists gitignore.template)"
check "reviewer reports folder made" yes "$(exists .agent/reviewer-reports)"
check "old reviews folder not made" no "$(exists .agent/reviews)"
check "rules folder made" yes "$(exists .agent/rules)"
check "daily reviews folder made" yes "$(exists .agent/to-manager/daily-reviews)"
check "status file for the manager copied" yes "$(exists .agent/to-manager/status.md)"
check "retro is in to-manager" yes "$(exists .agent/to-manager/retro.md)"
check "no retro left in .agent" no "$(exists .agent/retro.md)"
check "to-manager ignored by git" yes "$(git -C "$project" check-ignore -q .agent/to-manager/status.md && echo yes || echo no)"
check ".agent ignored by git" yes "$(git -C "$project" check-ignore -q .agent/questions.md && echo yes || echo no)"
check "runbook ignored by git" yes "$(git -C "$project" check-ignore -q docs/runbook.md && echo yes || echo no)"
check "pre-commit hook on" .githooks "$(git -C "$project" config core.hooksPath)"
second_run=$(bash "$template/setup-project.sh" "$project")
check "second run copies nothing" yes "$(grep -q 'Copied 0 files. Added 0 lines' <<<"$second_run" && echo yes || echo no)"
check "second run lists skipped files" yes "$(grep -q 'CLAUDE.md' <<<"$second_run" && echo yes || echo no)"
check "second run makes no commit" 1 "$(commit_count "$project")"

existing_repo="$work_folder/existing"
git init -q -b main "$existing_repo"
echo "my app" > "$existing_repo/app.txt"
git -C "$existing_repo" add app.txt
git -C "$existing_repo" commit -q -m "my own first commit"
bash "$template/setup-project.sh" "$existing_repo" >/dev/null
check "repo with commits: setup commits nothing" 1 "$(commit_count "$existing_repo")"
check "repo with commits: kit files left for the user" yes "$(git -C "$existing_repo" status --porcelain | grep -q CLAUDE.md && echo yes || echo no)"

echo "== build loop and designer git steps"
loop_skill="$project/.claude/skills/agent-loop/SKILL.md"
check "loop pulls main before a task branch" yes "$(grep -q '`git checkout main`, then `git pull --ff-only`' "$loop_skill" && echo yes || echo no)"
check "loop says who marks a task done" yes "$(grep -q 'You, the orchestrator, are the one who sets a task to `done`' "$loop_skill" && echo yes || echo no)"
check "settings allow git pull --ff-only" 1 "$(jq '[.permissions.allow[] | select(. == "Bash(git pull --ff-only)")] | length' "$project/.claude/settings.json")"
check "loop takes in staged rules before a task" yes "$(grep -q 'bash ~/.claude/agent-kit/take-rules.sh' "$loop_skill" && echo yes || echo no)"
check "settings allow take-rules" 1 "$(jq '[.permissions.allow[] | select(. == "Bash(bash ~/.claude/agent-kit/take-rules.sh)")] | length' "$project/.claude/settings.json")"
check "designer works on a design branch" yes "$(grep -q 'git checkout -b design' "$project/.claude/skills/designer/SKILL.md" && echo yes || echo no)"

echo "== pre-commit hook"
echo "notes" > "$project/notes.txt"
check "unset check.sh refuses commit" refused "$(try_commit "first")"
set_check_result pass
check "template itself has no secrets" committed "$(try_commit "initial")"
check "full scan of template is clean" 0 "$(cd "$project" && bash scripts/scan-secrets.sh --all >/dev/null 2>&1; echo $?)"

mkdir -p "$project/src"
echo 'export const greeting = "hello";' > "$project/src/app.js"
set_check_result fail
check "failing checks refuse commit" refused "$(try_commit "app")"
set_check_result pass
check "passing checks allow commit" committed "$(try_commit "app")"

echo 'const awsKey = "AKIAABCDEFGHIJKLMNOP";' > "$project/src/config.js"
check "AWS key refused" refused "$(try_commit "key")"
echo 'const password = "hunter2hunter2";' > "$project/src/config.js"
check "password in code refused" refused "$(try_commit "password")"
printf -- '-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n' > "$project/src/config.js"
check "private key refused" refused "$(try_commit "private key")"
echo 'const password = process.env.DB_PASSWORD;' > "$project/src/config.js"
check "reading a password from the environment is fine" committed "$(try_commit "env password")"
echo "DB_PASSWORD=" > "$project/.env.example"
check ".env.example allowed" committed "$(try_commit "example")"
echo "DB_PASSWORD=real" > "$project/.env"
git -C "$project" add -f .env >/dev/null 2>&1
check ".env refused even when forced" refused "$(git -C "$project" commit --quiet -m env >/dev/null 2>&1 && echo committed || echo refused)"
git -C "$project" rm --cached --quiet .env
rm "$project/.env"

echo "== review diff"
git -C "$project" checkout --quiet -b t-01-greeting
echo 'export const greeting = "hello, world";' > "$project/src/app.js"
echo "Design note that the reviewer must not see." >> "$project/docs/design.md"
try_commit "MESSAGE-THE-REVIEWER-MUST-NOT-SEE" >/dev/null
review_output=$(cd "$project" && bash scripts/review-diff.sh)
check "diff shows code" yes "$(grep -q 'hello, world' <<<"$review_output" && echo yes || echo no)"
check "diff hides docs" no "$(grep -q 'Design note' <<<"$review_output" && echo yes || echo no)"
check "diff hides commit message" no "$(grep -q 'MESSAGE-THE-REVIEWER' <<<"$review_output" && echo yes || echo no)"

echo "== reviewer guard"
guard_decision() {
  (cd "$project" && CLAUDE_PROJECT_DIR="$project" bash .claude/hooks/reviewer-guard.sh <<<"$1") \
    | jq -r '.hookSpecificOutput.permissionDecision // "allow"' 2>/dev/null | grep . || echo allow
}
read_call() { jq -nc --arg p "$1" '{tool_name: "Read", tool_input: {file_path: $p}}'; }
grep_call() { jq -nc --arg p "$1" '{tool_name: "Grep", tool_input: {pattern: "x", path: $p}}'; }
bash_call() { jq -nc --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}'; }

check "read app code" allow "$(guard_decision "$(read_call "$project/src/app.js")")"
check "read design" deny "$(guard_decision "$(read_call "$project/docs/design.md")")"
check "read prd, relative" deny "$(guard_decision "$(read_call "docs/prd.md")")"
check "read questions" deny "$(guard_decision "$(read_call "$project/.agent/questions.md")")"
check "read distributed rules" allow "$(guard_decision "$(read_call "$project/.agent/rules/coding-style.md")")"
check "read decisions, relative" allow "$(guard_decision "$(read_call ".agent/rules/user-decisions.md")")"
check "grep distributed rules" allow "$(guard_decision "$(grep_call "$project/.agent/rules")")"
check "read status for the manager" deny "$(guard_decision "$(read_call "$project/.agent/to-manager/status.md")")"
check "read reviewer reports" deny "$(guard_decision "$(read_call "$project/.agent/reviewer-reports/t-01.md")")"
check "rules folder is no way out" deny "$(guard_decision "$(read_call "$project/.agent/rules/../questions.md")")"
check "code folder is no way out" deny "$(guard_decision "$(read_call "$project/src/../docs/design.md")")"
check "read README" deny "$(guard_decision "$(read_call "$project/README.md")")"
check "read CLAUDE.md" deny "$(guard_decision "$(read_call "$project/CLAUDE.md")")"
check "read commit message file" deny "$(guard_decision "$(read_call "$project/.git/COMMIT_EDITMSG")")"
check "grep app folder" allow "$(guard_decision "$(grep_call "$project/src")")"
check "grep whole project" deny "$(guard_decision "$(grep_call "")")"
check "grep docs" deny "$(guard_decision "$(grep_call "docs")")"
check "review diff script" allow "$(guard_decision "$(bash_call "bash scripts/review-diff.sh")")"
check "git diff" allow "$(guard_decision "$(bash_call "git diff main -- src")")"
check "git log" deny "$(guard_decision "$(bash_call "git log --oneline")")"
check "git show" deny "$(guard_decision "$(bash_call "git show HEAD")")"
check "git -C . log" deny "$(guard_decision "$(bash_call "git -C . log")")"
check "cat design" deny "$(guard_decision "$(bash_call "cat docs/design.md")")"
check "cat app code" allow "$(guard_decision "$(bash_call "cat src/app.js")")"

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]
