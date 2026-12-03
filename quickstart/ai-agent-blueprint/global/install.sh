#!/bin/bash
# Installs the agent kit into ~/.claude so its guards apply to every project.
#
#   bash global/install.sh             install or update
#   bash global/install.sh --uninstall remove the kit's hooks and rules from settings
#
# Your existing ~/.claude/settings.json is backed up first and MERGED, never replaced:
# the kit's old entries are swapped for the current ones, and everything else is kept.

set -euo pipefail

source_folder="$(cd "$(dirname "$0")/agent-kit" && pwd)"
claude_folder="$HOME/.claude"
kit_folder="$claude_folder/agent-kit"
settings_file="$claude_folder/settings.json"
backup_folder="$claude_folder/backups"

if ! command -v jq >/dev/null; then
  echo "jq is needed. Install it with: brew install jq (macOS) or apt install jq (Linux)" >&2
  exit 1
fi

mode="install"
if [ "${1:-}" = "--uninstall" ]; then
  mode="uninstall"
fi

# 1. Back up the current settings.
mkdir -p "$backup_folder"
[ -f "$settings_file" ] || echo '{}' > "$settings_file"
jq empty "$settings_file" || { echo "$settings_file is not valid JSON; fix it first." >&2; exit 1; }
backup_file="$backup_folder/settings.json.$(date +%Y%m%d-%H%M%S)"
cp "$settings_file" "$backup_file"
echo "Backed up settings to $backup_file"

# 2. Copy the kit's scripts. The state folder (usage reading, ntfy topic) is kept.
if [ "$mode" = "install" ]; then
  mkdir -p "$kit_folder/state"
  rsync -a --delete --exclude 'state/' "$source_folder/" "$kit_folder/"
  echo "Copied the kit to $kit_folder"
fi

# 3. Merge the settings.
# Kit entries are recognised by "agent-kit/" in their command, so old versions are replaced.
kit_settings="$source_folder/settings.agent-kit.json"
merged_settings=$(jq --arg mode "$mode" --slurpfile kit "$kit_settings" '
  def is_kit_entry: any(.hooks[]?; (.command // "") | contains("agent-kit/"));

  ($kit[0]) as $kit
  # Drop the kit hooks this script added before, and the old status line.
  | .hooks = ((.hooks // {}) | with_entries(.value |= map(select(is_kit_entry | not))))
  | if ((.statusLine.command // "") | contains("agent-kit/")) then del(.statusLine) else . end
  | .permissions.deny = ((.permissions.deny // []) - $kit.permissions.deny)
  # Add the current kit hooks and rules.
  | if $mode == "install" then
      .hooks = (reduce ($kit.hooks | to_entries[]) as $event (.hooks;
                  .[$event.key] = ((.[$event.key] // []) + $event.value)))
      | .permissions.deny = (.permissions.deny + $kit.permissions.deny)
    else . end
  # Tidy up empty sections.
  | .hooks |= with_entries(select(.value | length > 0))
  | if (.hooks | length) == 0 then del(.hooks) else . end
  | if (.permissions.deny | length) == 0 then del(.permissions.deny) else . end
  | if (.permissions // {} | length) == 0 then del(.permissions) else . end
' "$settings_file")

temporary_file="$settings_file.tmp"
echo "$merged_settings" > "$temporary_file"
jq empty "$temporary_file"
mv "$temporary_file" "$settings_file"

if [ "$mode" = "install" ]; then
  echo "Agent kit hooks and rules are in $settings_file. Start a new session for them to take effect."
else
  echo "Agent kit hooks and rules removed from $settings_file. The scripts are still in $kit_folder; delete that folder to remove them too."
fi
echo "To undo this run: cp \"$backup_file\" \"$settings_file\""
