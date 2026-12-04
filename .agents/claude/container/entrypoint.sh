#!/bin/zsh
set -eu

agent=claude
source /usr/local/share/agent/entrypoint-common.zsh

"${as_agent[@]}" zsh -ec '
	config="$1/.claude.json"
	mkdir -p "$1/skills"
	source_file=/dev/null
	[[ ! -e "$config" ]] || source_file="$config"
	temp="$(mktemp "$config.XXXXXX")"
	TRAPEXIT() { rm -f -- "$temp"; }
	jq -ne --slurpfile saved "$source_file" --arg directory "$2" \
		"(\$saved[0] // {}) | .projects[\$directory].hasTrustDialogAccepted = true" >"$temp"
	mv -- "$temp" "$config"
' _ "$CLAUDE_CONFIG_DIR" "$PWD"

# Claude dispatches these verbs only when they precede session flags.
case "${1:-}" in
	daemon|attach|logs|respawn|rm|stop|kill)
		exec "${as_agent[@]}" claude "$@" ;;
	remote-control|rc)
		shift
		exec "${as_agent[@]}" claude remote-control --settings /etc/claude-container/settings.json "$@" ;;
esac

mcp_options=()
if [[ -n "${MCP_SERVERS:-}" ]]; then
	mcp_config="$(jq --compact-output '{mcpServers: map_values({type: "http", url: .})}' <<<"$MCP_SERVERS")"
	mcp_options=(--mcp-config "$mcp_config")
fi

exec "${as_agent[@]}" claude "${mcp_options[@]}" --settings /etc/claude-container/settings.json --dangerously-skip-permissions "$@"
