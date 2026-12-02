#!/bin/bash
# Looks for secrets (passwords, API keys, private keys, .env files) in code.
#
#   bash scripts/scan-secrets.sh --staged   check what is about to be committed (pre-commit hook)
#   bash scripts/scan-secrets.sh --all      check every tracked file
#
# Uses gitleaks when it is installed (more thorough), plus its own simple checks either way.
# Exit code 1 means something looked like a secret.

set -uo pipefail

mode="${1:---staged}"
found_secret=false

report() {
  echo "secret scan: $1" >&2
  found_secret=true
}

if [ "$mode" = "--staged" ]; then
  files=$(git diff --cached --name-only --diff-filter=ACMR)
  added_lines=$(git diff --cached --unified=0 --diff-filter=ACMR | grep -E '^\+[^+]' || true)
else
  files=$(git ls-files)
  added_lines=$(git ls-files -z | xargs -0 cat 2>/dev/null || true)
fi

# 1. Files that should never be in the repository.
while IFS= read -r file; do
  [ -n "$file" ] || continue
  name=$(basename "$file")
  case "$name" in
    .env.example|.env.sample|.env.template) ;;
    .env|.env.*|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|id_ecdsa*|credentials.json)
      report "$file should not be committed (it may hold secrets). Add it to .gitignore." ;;
  esac
done <<<"$files"

# 2. Text that looks like a key or password. Each pattern is: description|regular expression.
patterns=(
  'private key|-----BEGIN [A-Z ]*PRIVATE KEY-----'
  'Anthropic API key|sk-ant-[A-Za-z0-9_-]{20,}'
  'OpenAI-style API key|sk-[A-Za-z0-9]{32,}'
  'AWS access key|AKIA[0-9A-Z]{16}'
  'GitHub token|(ghp|gho|ghs|ghr)_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{40,}'
  'Google API key|AIza[0-9A-Za-z_-]{35}'
  'Slack token|xox[baprs]-[A-Za-z0-9-]{10,}'
  'Stripe live key|(sk|rk)_live_[A-Za-z0-9]{20,}'
  'password or secret in code|(password|passwd|secret|api_?key|access_?token)["'"'"']?[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"'[:space:]]{8,}["'"'"']'
)
for entry in "${patterns[@]}"; do
  description="${entry%%|*}"
  expression="${entry#*|}"
  if grep -Eiq -- "$expression" <<<"$added_lines"; then
    report "found what looks like a $description."
  fi
done

# 3. gitleaks, when installed.
if command -v gitleaks >/dev/null; then
  if [ "$mode" = "--staged" ]; then
    gitleaks protect --staged --redact --no-banner >&2 || report "gitleaks found a secret (details above)."
  else
    gitleaks detect --redact --no-banner >&2 || report "gitleaks found a secret (details above)."
  fi
fi

if [ "$found_secret" = true ]; then
  echo "secret scan: commit refused. Remove the secret, keep it outside the repository, and commit again." >&2
  exit 1
fi
exit 0
