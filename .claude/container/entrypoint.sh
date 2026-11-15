#!/bin/sh
set -eu

export HOME=/home/claude
export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

mkdir -p "$CLAUDE_CONFIG_DIR/skills"
chown claude:claude "$CLAUDE_CONFIG_DIR"

config="$CLAUDE_CONFIG_DIR/.claude.json"

if [ ! -f "$config" ]; then
  printf '{}\n' > "$config"
fi

jq '.projects["/data"].hasTrustDialogAccepted = true' \
  "$config" > "$config.tmp"
mv "$config.tmp" "$config"
chown claude:claude "$config"

setpriv --reuid=claude --regid=claude --init-groups \
  git config --global --add safe.directory /data

cd /data

exec setpriv --reuid=claude --regid=claude --init-groups \
  claude \
  --settings /etc/claude-container/settings.json \
  --dangerously-skip-permissions \
  "$@"
