#!/bin/bash
# Adds the agent kit's project files to a project folder.
#
#   bash project-template/setup-project.sh <project folder>
#
# Never overwrites: files that already exist are skipped and listed, so you can merge by hand.
# In a repository with no commits yet, commits the kit files on main. Then turns on the git
# pre-commit hook (secret scan + scripts/check.sh).
# The global part of the kit (~/.claude) is installed separately with global/install.sh.

set -euo pipefail

template_folder="$(cd "$(dirname "$0")" && pwd)"
project_folder="${1:?Usage: bash setup-project.sh <project folder>}"
mkdir -p "$project_folder"
project_folder="$(cd "$project_folder" && pwd)"

# Files in the template that are not copied as they are.
not_copied='^\./(setup-project\.sh|gitignore\.template|\.claude/settings\.template\.json)$'

copied=()
skipped=()

copy_if_missing() {
  local source_file="$1" target_file="$2"
  if [ -e "$target_file" ]; then
    skipped+=("${target_file#"$project_folder"/}")
  else
    mkdir -p "$(dirname "$target_file")"
    cp "$source_file" "$target_file"
    copied+=("${target_file#"$project_folder"/}")
  fi
}

cd "$template_folder"
while IFS= read -r relative_file; do
  grep -Eq "$not_copied" <<<"$relative_file" && continue
  copy_if_missing "$template_folder/$relative_file" "$project_folder/${relative_file#./}"
done < <(find . -type f ! -name '.DS_Store' | sort)

copy_if_missing "$template_folder/.claude/settings.template.json" "$project_folder/.claude/settings.json"

# .gitignore: add the kit's lines that are missing, keep the rest.
touch "$project_folder/.gitignore"
added_ignore_lines=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  if ! grep -qxF -- "$line" "$project_folder/.gitignore"; then
    echo "$line" >> "$project_folder/.gitignore"
    added_ignore_lines=$((added_ignore_lines + 1))
  fi
done < "$template_folder/gitignore.template"

mkdir -p "$project_folder/.agent/state" "$project_folder/.agent/reviewer-reports" \
  "$project_folder/.agent/plans" "$project_folder/.agent/rules" \
  "$project_folder/.agent/to-manager/daily-reviews"
chmod +x "$project_folder/.githooks/pre-commit" "$project_folder"/scripts/*.sh "$project_folder/.claude/hooks/"*.sh

cd "$project_folder"
if [ ! -d .git ]; then
  git init --quiet --initial-branch=main
  echo "Created a git repository on branch main."
fi

# The first commit holds the kit files, so main exists for task branches and review diffs.
# It comes before the pre-commit hook is on, because scripts/check.sh fails on purpose until
# the project sets it up. The secret scan still runs on it.
first_commit=none
if ! git rev-parse --verify --quiet HEAD >/dev/null; then
  for kit_file in .gitignore "${copied[@]}"; do
    git check-ignore -q -- "$kit_file" || git add -- "$kit_file"
  done
  if ! git diff --cached --quiet; then
    if ! scan_output=$(bash scripts/scan-secrets.sh --staged 2>&1); then
      echo "$scan_output" >&2
      exit 1
    fi
    if ! git commit --quiet -m "Add the agent kit"; then
      echo "Could not make the first commit. Set git user.name and user.email, then run this script again." >&2
      exit 1
    fi
    first_commit=$(git rev-parse --short HEAD)
  fi
fi
git config core.hooksPath .githooks

# A push URL that cannot work, so an agent's push fails however the command is spelled.
# It stays when the user adds the real URL with "git remote set-url origin <url>"; the
# user pushes with that URL by name: git push "$(git remote get-url origin)" <branch>.
git config remote.origin.pushurl no_push

echo "Copied ${#copied[@]} files. Added $added_ignore_lines lines to .gitignore."
if [ "$first_commit" != none ]; then
  echo "First commit on main: $first_commit (the kit files)."
fi
echo "Pre-commit hook is on (git config core.hooksPath .githooks)."
echo "Pushing to origin is off for agents (remote.origin.pushurl is no_push)."
echo "  Add the remote:  git remote set-url origin <url>  (git remote add refuses now)"
echo "  Push yourself:   git push \"\$(git remote get-url origin)\" <branch>"
# Branch protection: with no remote yet this only says so; the agent loop refuses to start
# a task until main is protected (UD-10). A remote that is not protected yet is reported,
# not a failure, because the user may set it up after this script.
bash scripts/check-branch-protection.sh --setup 2>&1 || true
if [ ${#skipped[@]} -gt 0 ]; then
  echo "Skipped, because they already exist (merge by hand if needed):"
  printf '  %s\n' "${skipped[@]}"
fi
echo "Next: open a session in $project_folder on Opus and use the designer skill."
