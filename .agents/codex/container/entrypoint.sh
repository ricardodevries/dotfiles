#!/bin/zsh
set -eu

agent=codex
source /usr/local/share/agent/entrypoint-common.zsh

{
	cat /etc/codex/defaults.toml
	jq -nr --arg project "$PWD" --argjson servers "${MCP_SERVERS:-null}" '
		"\n[projects.\($project | tojson)]\ntrust_level = \"trusted\"",
		(($servers // {}) | to_entries[] | "\n[mcp_servers.\(.key | tojson)]\nurl = \(.value | tojson)")
	'
} >/etc/codex/config.toml

instructions=()
if [[ -f /etc/agent-instructions/AGENTS.md ]]; then
	developer_instructions="$(jq -Rs . /etc/agent-instructions/AGENTS.md)"
	instructions=(--config "developer_instructions=$developer_instructions")
fi
exec "${as_agent[@]}" codex --dangerously-bypass-approvals-and-sandbox --no-daemon "${instructions[@]}" "$@"
