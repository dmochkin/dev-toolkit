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
workflow="$project/.github/workflows/checks.yml"
check "CI workflow copied" yes "$(exists .github/workflows/checks.yml)"
check "CI workflow is in the first commit" yes "$(git -C "$project" ls-files --error-unmatch .github/workflows/checks.yml >/dev/null 2>&1 && echo yes || echo no)"
check "CI runs on pull requests" yes "$(grep -q '^  pull_request:' "$workflow" && echo yes || echo no)"
check "CI runs the secret scan" yes "$(grep -q 'run: bash scripts/scan-secrets.sh --all' "$workflow" && echo yes || echo no)"
check "CI runs check.sh" yes "$(grep -q 'run: bash scripts/check.sh' "$workflow" && echo yes || echo no)"
check "CI runs on Linux" yes "$(grep -q 'runs-on: ubuntu-' "$workflow" && echo yes || echo no)"
repo_workflow="$(cd "$template/../../.." && pwd)/.github/workflows/tests.yml"
for checked_workflow in "$workflow" "$repo_workflow"; do
  check "$(basename "$checked_workflow"): no third-party actions" 0 "$(grep -c 'uses:' "$checked_workflow")"
  check "$(basename "$checked_workflow"): reads only" yes "$(grep -q 'contents: read' "$checked_workflow" && echo yes || echo no)"
done
for suite in quickstart/ai-agent-blueprint/tests/test-hooks.sh quickstart/ai-agent-blueprint/tests/test-template.sh tests/test-manager.sh; do
  check "dev-toolkit CI runs $suite" yes "$(grep -q "run: bash $suite" "$repo_workflow" && echo yes || echo no)"
done
check "push URL cannot work" no_push "$(git -C "$project" config remote.origin.pushurl)"
push_target="$work_folder/push-target.git"
git init -q --bare "$push_target"
git -C "$project" remote set-url origin "$push_target" 2>/dev/null
check "user can add the real URL with set-url" "$push_target" "$(git -C "$project" remote get-url origin)"
check "push to origin fails" failed "$(git -C "$project" push -q origin main >/dev/null 2>&1 && echo pushed || echo failed)"
check "push with -u, to origin, fails" failed "$(git -C "$project" push -q -u origin HEAD >/dev/null 2>&1 && echo pushed || echo failed)"
check "push URL survives set-url" no_push "$(git -C "$project" config remote.origin.pushurl)"
check "user's push by URL works" pushed "$(git -C "$project" push -q "$(git -C "$project" remote get-url origin)" main >/dev/null 2>&1 && echo pushed || echo failed)"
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
check "diff has no checks section without changes" no "$(grep -q 'Changes to the checks' <<<"$review_output" && echo yes || echo no)"
printf '#!/bin/bash\necho checks passed\n# weakened\n' > "$project/scripts/check.sh"
echo "# a quiet change to the reviewer" >> "$project/.claude/agents/reviewer.md"
try_commit "small cleanup" >/dev/null
review_output=$(cd "$project" && bash scripts/review-diff.sh)
checks_section=$(sed -n '/^## Changes to the checks/,/^$/p' <<<"$review_output")
check "diff names a changed check script" yes "$(grep -qx 'scripts/check.sh' <<<"$checks_section" && echo yes || echo no)"
check "diff names a changed kit file" yes "$(grep -qx '.claude/agents/reviewer.md' <<<"$checks_section" && echo yes || echo no)"
check "diff still hides kit file content" no "$(grep -q 'a quiet change to the reviewer' <<<"$review_output" && echo yes || echo no)"
check "reviewer rules flag check script changes" yes "$(grep -q 'Each one is always a finding' "$project/.claude/skills/reviewer-rules/SKILL.md" && echo yes || echo no)"

echo "== requirement tests (spec check)"
mkdir -p "$project/tests"
printf 'def test_r01_root_answers_hello():\n    pass\n\ndef test_r10_other():\n    pass\n' > "$project/tests/test_app.py"
printf 'class ThingTest { void testR02ListsThings() {} int color12 = 1; }\n' > "$project/tests/ThingTest.java"
requirement_output=$(cd "$project" && bash scripts/requirement-tests.sh)
check "PRD requirements found and matched" 0 "$(cd "$project" && bash scripts/requirement-tests.sh >/dev/null; echo $?)"
check "snake_case test listed for R-01" yes "$(grep -q 'tests/test_app.py:1:def test_r01_root_answers_hello' <<<"$requirement_output" && echo yes || echo no)"
check "camel-case test listed for R-02" yes "$(grep -q 'tests/ThingTest.java' <<<"$(sed -n '/^R-02:/,/^R-/p' <<<"$requirement_output")" && echo yes || echo no)"
check "R-1 is the same requirement as R-01" yes "$(cd "$project" && bash scripts/requirement-tests.sh R-1 | grep -q test_r01_root && echo yes || echo no)"
check "test_r10 is not taken for R-1" no "$(cd "$project" && bash scripts/requirement-tests.sh R-1 | grep -q test_r10 && echo yes || echo no)"
check "a word ending in digits is not a test name" "R-12: no test named after it" "$(cd "$project" && bash scripts/requirement-tests.sh R-12)"
check "missing test exits 1" 1 "$(cd "$project" && bash scripts/requirement-tests.sh R-03 >/dev/null; echo $?)"
check "the script itself is not a test" "R-01:" "$(cd "$project" && bash scripts/requirement-tests.sh R-01 | head -n 1)"
# N12: only test names and display names count.
mkdir -p "$project/src" "$project/web/__tests__" "$project/pkg"
printf 'def test_root():\n    r1 = client.get("/")\n    # R-02 todo\n    assert r1\n' > "$project/tests/test_loose.py"
check "N12: a variable r1 is not a test for R-01" no "$(cd "$project" && bash scripts/requirement-tests.sh R-01 | grep -q test_loose && echo yes || echo no)"
check "N12: a comment is not a test for R-02" no "$(cd "$project" && bash scripts/requirement-tests.sh R-02 | grep -q test_loose && echo yes || echo no)"
printf 'it("R-03 lists things", () => {});\ndescribe(`R-04 search`, () => {});\n' > "$project/web/__tests__/things.js"
printf 'func TestR05Root(t *testing.T) {\n  t.Run("R-06 empty", func(t *testing.T) {})\n}\n' > "$project/pkg/root_test.go"
printf '@DisplayName("R-07 saves a thing")\nvoid saves() {}\n' > "$project/tests/SaveTest.java"
for found_id in R-03 R-04 R-05 R-06 R-07; do
  check "N12: $found_id found in a test name or display name" 0 "$(cd "$project" && bash scripts/requirement-tests.sh "$found_id" >/dev/null; echo $?)"
done
check "N12: the spec check writes no errors" "" "$(cd "$project" && bash scripts/requirement-tests.sh R-04 2>&1 >/dev/null)"
printf 'def test_r08_found():\n    pass\n' > "$project/src/latest.py"
check "N12: a file with test inside a word is not a test file" 1 "$(cd "$project" && bash scripts/requirement-tests.sh R-08 >/dev/null; echo $?)"
printf 'def test_r1_root():\n    pass\n' > "$project/tests/test_short.py"
check "N12: a one-digit id in a name does not count" no "$(cd "$project" && bash scripts/requirement-tests.sh R-01 | grep -q test_short && echo yes || echo no)"
rm -f "$project/tests/test_loose.py" "$project/tests/test_short.py" "$project/tests/SaveTest.java" "$project/src/latest.py"
rm -rf "$project/web" "$project/pkg"
check "loop runs the spec check" yes "$(grep -q 'bash scripts/requirement-tests.sh <the task' "$project/.claude/skills/agent-loop/SKILL.md" && echo yes || echo no)"
check "tasks list their requirements" yes "$(grep -q '^- Requirements: R-01' "$project/.agent/tasks.md" && echo yes || echo no)"

echo "== branch protection check"
# A stand-in for gh answers from files: auth (exit code of gh auth status), and for each API
# path a body file and an optional .status file (exit code), named after the path's last part.
fake_gh_dir="$work_folder/fake-gh"
fake_bin="$work_folder/fake-bin"
mkdir -p "$fake_gh_dir" "$fake_bin"
cat > "$fake_bin/gh" <<'FAKE_GH'
#!/bin/bash
case "$1" in
  auth) exit "$(cat "$FAKE_GH_DIR/auth" 2>/dev/null || echo 0)" ;;
  api)
    echo "$2" >> "$FAKE_GH_DIR/calls"
    case "$2" in */rules/branches/*) answer=rules ;; */protection) answer=protection ;; */rulesets/*) answer=ruleset ;; *) exit 9 ;; esac
    cat "$FAKE_GH_DIR/$answer"
    exit "$(cat "$FAKE_GH_DIR/$answer.status" 2>/dev/null || echo 0)" ;;
esac
exit 9
FAKE_GH
chmod +x "$fake_bin/gh"
bp_repo="$work_folder/bp-repo"
git init -q -b main "$bp_repo"
mkdir -p "$bp_repo/scripts"
cp "$template/scripts/check-branch-protection.sh" "$bp_repo/scripts/"
git -C "$bp_repo" config remote.origin.pushurl no_push
fake_answers() { # auth-exit rules-body rules-exit protection-body protection-exit [ruleset-body]
  rm -f "$fake_gh_dir"/*
  echo "$1" > "$fake_gh_dir/auth"
  printf '%s' "$2" > "$fake_gh_dir/rules"; echo "$3" > "$fake_gh_dir/rules.status"
  printf '%s' "$4" > "$fake_gh_dir/protection"; echo "$5" > "$fake_gh_dir/protection.status"
  printf '%s' "${6:-{\"name\":\"main\",\"current_user_can_bypass\":\"never\"}}" > "$fake_gh_dir/ruleset"
}
# A ruleset (id 7) with all four rules, and the same as classic protection that binds admins.
ruleset_rules='[{"type":"pull_request","ruleset_id":7},{"type":"non_fast_forward","ruleset_id":7},{"type":"deletion","ruleset_id":7},{"type":"required_status_checks","ruleset_id":7,"parameters":{"required_status_checks":[{"context":"checks"}]}}]'
not_protected='{"message":"Branch not protected"}
gh: Branch not protected (HTTP 404)'
protection_check() { # prints the exit code, then the output
  local output status
  output=$(cd "$bp_repo" && PATH="$fake_bin:$PATH" FAKE_GH_DIR="$fake_gh_dir" bash scripts/check-branch-protection.sh "$@" 2>&1)
  status=$?
  printf '%s\n%s' "$status" "$output"
}
exit_of() { head -n 1 <<<"$1"; }
says() { grep -q -- "$2" <<<"$1" && echo yes || echo no; }

result=$(protection_check --setup)
check "no remote, setup: passes" 0 "$(exit_of "$result")"
check "no remote, setup: says it is not checked yet" yes "$(says "$result" 'not checked yet')"
result=$(protection_check)
check "no remote, first task: refuses" 1 "$(exit_of "$result")"
check "no remote, first task: says the remote is missing" yes "$(says "$result" 'has no remote')"

git -C "$bp_repo" remote set-url origin https://gitlab.com/someone/app.git
result=$(protection_check)
check "not GitHub: refuses" 1 "$(exit_of "$result")"
check "not GitHub: says so" yes "$(says "$result" 'not a GitHub repository')"

git -C "$bp_repo" remote set-url origin git@github.com:someone/app.git
classic_protected='{"required_pull_request_reviews":{"required_approving_review_count":0},"allow_force_pushes":{"enabled":false},"allow_deletions":{"enabled":false},"enforce_admins":{"enabled":true},"required_status_checks":{"contexts":["checks"]}}'
fake_answers 0 '[]' 0 "$classic_protected" 0
result=$(protection_check)
check "classic protection: passes" 0 "$(exit_of "$result")"
check "classic protection: names the repository from an ssh URL" yes "$(says "$result" 'main in someone/app is protected')"
check "the check only reads (no method, no fields)" "" "$(grep -E -- '-X|--method|-f|-F' "$fake_gh_dir/calls")"

git -C "$bp_repo" remote set-url origin https://github.com/someone/app.git
fake_answers 0 "$ruleset_rules" 0 "$not_protected" 1
result=$(protection_check)
check "ruleset protection: passes" 0 "$(exit_of "$result")"
check "ruleset protection: names the repository from an https URL" yes "$(says "$result" 'someone/app')"
check "ruleset protection: reads the ruleset's bypass" yes "$(grep -q 'repos/someone/app/rulesets/7' "$fake_gh_dir/calls" && echo yes || echo no)"

# N2: protection the user (the admin) can bypass does not count.
fake_answers 0 '[]' 0 "$(jq -c '.enforce_admins.enabled = false' <<<"$classic_protected")" 0
result=$(protection_check)
check "N2: classic, admins may bypass: refuses" 1 "$(exit_of "$result")"
check "N2: classic, admins may bypass: says how to fix" yes "$(says "$result" 'Do not allow bypassing the above settings')"
fake_answers 0 "$ruleset_rules" 0 "$not_protected" 1 '{"name":"main","current_user_can_bypass":"always"}'
result=$(protection_check)
check "N2: ruleset you can bypass: refuses" 1 "$(exit_of "$result")"
check "N2: ruleset you can bypass: names it" yes "$(says "$result" 'you can bypass them: main (7)')"
fake_answers 0 "$ruleset_rules" 0 "$not_protected" 1 '{"name":"main","current_user_can_bypass":"pull_requests_only"}'
check "N2: ruleset bypass for pull requests: refuses" 1 "$(exit_of "$(protection_check)")"
fake_answers 0 '[]' 0 "$(jq -c 'del(.required_status_checks)' <<<"$classic_protected")" 0
result=$(protection_check)
check "N2: no required check: refuses" 1 "$(exit_of "$result")"
check "N2: no required check: says only that" yes "$(says "$result" 'not protected enough: the "checks" job must be a required status check.')"
fake_answers 0 '[]' 0 "$(jq -c '.required_status_checks = {"contexts":[],"checks":[{"context":"checks","app_id":15368}]}' <<<"$classic_protected")" 0
check "N2: required check in the newer checks list: passes" 0 "$(exit_of "$(protection_check)")"
fake_answers 0 "$(jq -c 'map(select(.type != "required_status_checks"))' <<<"$ruleset_rules")" 0 "$not_protected" 1
check "N2: ruleset without the required check: refuses" 1 "$(exit_of "$(protection_check)")"
fake_answers 0 "$ruleset_rules" 0 "$not_protected" 1 'gh: Not Found (HTTP 404)'
echo 1 > "$fake_gh_dir/ruleset.status"
result=$(protection_check)
check "N2: ruleset unreadable: refuses" 1 "$(exit_of "$result")"
check "N2: ruleset unreadable: passes on gh's reason" yes "$(says "$result" 'could not read ruleset 7')"

fake_answers 0 '[]' 0 'gh: Branch not protected (HTTP 404)' 1
result=$(protection_check)
check "unprotected: refuses" 1 "$(exit_of "$result")"
check "unprotected: names every missing part" yes "$(says "$result" 'pull request; force pushes must be blocked; main must not be deletable; the "checks" job must be a required status check')"
check "unprotected, setup: still refuses once there is a remote" 1 "$(exit_of "$(protection_check --setup)")"

fake_answers 0 "$(jq -c 'map(select(.type != "non_fast_forward"))' <<<"$ruleset_rules")" 0 "$(jq -c '.allow_force_pushes.enabled = true | .required_pull_request_reviews = null' <<<"$classic_protected")" 0
result=$(protection_check)
check "force pushes allowed: refuses" 1 "$(exit_of "$result")"
check "force pushes allowed: says only that" yes "$(says "$result" 'not protected enough: force pushes must be blocked.')"

fake_answers 0 'gh: Upgrade to GitHub Pro or make this repository public to enable this feature. (HTTP 403)' 1 '' 1
result=$(protection_check)
check "cannot read the rules: refuses" 1 "$(exit_of "$result")"
check "cannot read the rules: passes on gh's reason" yes "$(says "$result" 'Upgrade to GitHub Pro')"

fake_answers 0 '[]' 0 'gh: Must have admin rights to Repository. (HTTP 403)' 1
result=$(protection_check)
check "cannot read the protection: refuses" 1 "$(exit_of "$result")"
check "cannot read the protection: passes on gh's reason" yes "$(says "$result" 'admin rights')"

fake_answers 1 '[]' 0 "$classic_protected" 0
result=$(protection_check)
check "gh not logged in: refuses" 1 "$(exit_of "$result")"
check "gh not logged in: says so" yes "$(says "$result" 'gh auth login')"

no_gh_bin="$work_folder/no-gh-bin"
mkdir -p "$no_gh_bin"
for tool in git jq sed cat; do ln -s "$(command -v "$tool")" "$no_gh_bin/$tool"; done
result=$(cd "$bp_repo" && PATH="$no_gh_bin" "$(command -v bash)" scripts/check-branch-protection.sh 2>&1; echo "exit $?")
check "gh missing: refuses" yes "$(says "$result" 'exit 1')"
check "gh missing: says gh is not installed" yes "$(says "$result" 'not installed')"

check "loop runs the check before any task" yes "$(grep -q 'Run `bash scripts/check-branch-protection.sh`' "$project/.claude/skills/agent-loop/SKILL.md" && echo yes || echo no)"
check "settings allow the check" 1 "$(jq '[.permissions.allow[] | select(. == "Bash(bash scripts/check-branch-protection.sh)")] | length' "$project/.claude/settings.json")"
check "setup reports the check" yes "$(grep -q 'Branch protection: not checked yet' <<<"$(bash "$template/setup-project.sh" "$work_folder/bp-setup")" && echo yes || echo no)"
check "review diff names the check as a check file" yes "$(grep -q 'scripts/check-branch-protection.sh' "$project/scripts/review-diff.sh" && echo yes || echo no)"

echo "== merged tasks (N8)"
mt_repo="$work_folder/mt-repo"
git init -q -b main "$mt_repo"
mkdir -p "$mt_repo/scripts"
cp "$template/scripts/merged-tasks.sh" "$mt_repo/scripts/"
mt() { git -C "$mt_repo" "$@" >/dev/null 2>&1; }
git -C "$mt_repo" commit -q --allow-empty -m start
mt branch t-01-empty
mt switch -c t-02-merged; git -C "$mt_repo" commit -q --allow-empty -m work
mt switch main; mt merge --no-ff -m "Merge pull request" t-02-merged
mt switch -c t-03-open; git -C "$mt_repo" commit -q --allow-empty -m wip
mt switch main
mt branch t-04-empty-later
mt_output=$(cd "$mt_repo" && bash scripts/merged-tasks.sh t-01-empty t-02-merged t-03-open t-04-empty-later t-05-none)
check "N8: a branch with no commits is not merged" yes "$(grep -qx 'no-commits t-01-empty' <<<"$mt_output" && echo yes || echo no)"
check "N8: git branch --merged would have listed it" yes "$(git -C "$mt_repo" branch --merged main | grep -q t-01-empty && echo yes || echo no)"
check "N8: a merged branch is merged" yes "$(grep -qx 'merged t-02-merged' <<<"$mt_output" && echo yes || echo no)"
check "N8: an open branch is not merged" yes "$(grep -qx 'not-merged t-03-open' <<<"$mt_output" && echo yes || echo no)"
check "N8: a branch made after a merge, no commits" yes "$(grep -qx 'no-commits t-04-empty-later' <<<"$mt_output" && echo yes || echo no)"
check "N8: a missing branch says so" yes "$(grep -qx 'missing t-05-none' <<<"$mt_output" && echo yes || echo no)"
check "N8: blocked is its own status" yes "$(grep -q 'blocked (stopped on a question)' "$project/.agent/tasks.md" && echo yes || echo no)"
check "N8: the loop no longer uses waiting for user for tasks" no "$(grep -Eq '(task to|in) .waiting for user' "$project/.claude/skills/agent-loop/SKILL.md" && echo yes || echo no)"
check "N8: settings allow the script" 1 "$(jq '[.permissions.allow[] | select(. == "Bash(bash scripts/merged-tasks.sh:*)")] | length' "$project/.claude/settings.json")"

echo "== setup by project name"
name_home="$work_folder/name-home"
name_output=$(HOME="$name_home" bash "$template/setup-project.sh" my-app 2>&1)
named="$name_home/Developer/my-app"
check "a bare name makes ~/Developer/<name>" yes "$([ -f "$named/CLAUDE.md" ] && echo yes || echo no)"
check "setup copies the rules" yes "$([ -f "$named/.agent/rules/coding-style.md" ] && [ -f "$named/.agent/rules/user-decisions.md" ] && echo yes || echo no)"
rules_repo="$(cd "$template/../../.." && pwd)"
if git -C "$rules_repo" rev-parse --verify --quiet main >/dev/null; then
  check "rules are main's copy" yes "$(git -C "$rules_repo" show main:rules/user-decisions.md | cmp -s - "$named/.agent/rules/user-decisions.md" && echo yes || echo no)"
fi
check "setup reports the rules" yes "$(grep -q 'rule files to .agent/rules/' <<<"$name_output" && echo yes || echo no)"
check "rules are not committed" no "$(git -C "$named" ls-files .agent/rules | grep -q . && echo yes || echo no)"
check "a bad name is refused" refused "$(HOME="$name_home" bash "$template/setup-project.sh" 'bad name!' >/dev/null 2>&1 && echo made || echo refused)"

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
check "review diff against a base" allow "$(guard_decision "$(bash_call "bash scripts/review-diff.sh main")")"
check "checks script" allow "$(guard_decision "$(bash_call "bash scripts/check.sh")")"
check "git diff" deny "$(guard_decision "$(bash_call "git diff main -- src")")"
check "git log" deny "$(guard_decision "$(bash_call "git log --oneline")")"
check "git show" deny "$(guard_decision "$(bash_call "git show HEAD")")"
check "git -C . log" deny "$(guard_decision "$(bash_call "git -C . log")")"
check "cat design" deny "$(guard_decision "$(bash_call "cat docs/design.md")")"
check "cat app code (use Read)" deny "$(guard_decision "$(bash_call "cat src/app.js")")"
# The rescan's N6 probes: each of these used to get past the guard.
glob_call() { jq -nc --arg p "$1" --arg g "$2" '{tool_name: "Glob", tool_input: {path: $p, pattern: $g}}'; }
grep_glob_call() { jq -nc --arg p "$1" --arg g "$2" '{tool_name: "Grep", tool_input: {pattern: "x", path: $p, glob: $g}}'; }
mkdir -p "$project/src" "$work_folder/other/docs"
ln -sf ../docs/design.md "$project/src/link.md"
check "N6: read design with a double slash" deny "$(guard_decision "$(read_call "/$project/docs/design.md")")"
check "N6: read design through a symlink" deny "$(guard_decision "$(read_call "$project/src/link.md")")"
check "N6: read another project's docs" deny "$(guard_decision "$(read_call "$work_folder/other/docs/design.md")")"
check "N6: glob climbs out of src" deny "$(guard_decision "$(glob_call src '../docs/*')")"
check "N6: grep glob climbs out of src" deny "$(guard_decision "$(grep_glob_call src '../**')")"
check "N6: glob with an absolute pattern" deny "$(guard_decision "$(glob_call src '/etc/*')")"
check "N6: grep another project" deny "$(guard_decision "$(grep_call "$work_folder/other")")"
check "N6: glob inside src allowed" allow "$(guard_decision "$(glob_call src '**/*.js')")"
check "N6: grep with a file filter allowed" allow "$(guard_decision "$(grep_glob_call src '*.js')")"
check "N6: grep regex with dots allowed" allow "$(guard_decision "$(jq -nc '{tool_name: "Grep", tool_input: {pattern: "a\\.\\.b", path: "src"}}')")"
rm "$project/src/link.md"
check "N7: review diff lists itself as a check file" yes "$(grep -q 'scripts/review-diff.sh' <<<"$(sed -n '/checks_and_kit_files=(/,/)/p' "$project/scripts/review-diff.sh")" && echo yes || echo no)"
# The review's L5 probes: each of these used to get past the guard.
for denied in "git diff main" "git branch -v" "cat doc*/design.md" 'find . -name "*.md" -exec cat {} +' \
              'grep -rn "" . --include=*.md' "ls -R" "bash scripts/review-diff.sh; cat docs/design.md" \
              "bash scripts/review-diff.sh && ls -R" "bash scripts/review-diff.sh --output=/tmp/x" \
              "bash scripts/review-diff.sh main docs" "bash scripts/check.sh | tee /tmp/x" \
              $'bash scripts/check.sh\ncat docs/design.md' "bash -c 'cat docs/design.md'"; do
  check "L5 probe refused: $denied" deny "$(guard_decision "$(bash_call "$denied")")"
done

echo
echo "Passed: $passed  Failed: $failed"
[ "$failed" -eq 0 ]
