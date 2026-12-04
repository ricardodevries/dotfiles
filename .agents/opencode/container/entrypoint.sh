#!/bin/zsh
set -eu

agent=opencode
source /usr/local/share/agent/entrypoint-common.zsh

if [[ -n "${MCP_SERVERS:-}${SEARXNG_URL:-}" ]]; then
	OPENCODE_CONFIG_CONTENT="$(jq -c --argjson servers "${MCP_SERVERS:-null}" '
		if $servers then .mcp.servers += ($servers | map_values({type: "remote", url: .})) else . end |
		if (env.SEARXNG_URL // "") != "" then .websearch = {provider: "searxng"} else . end
	' <<<"${OPENCODE_CONFIG_CONTENT:-null}")"
	export OPENCODE_CONFIG_CONTENT
fi

# Some subcommands reject --standalone. Set the private-server default once.
if ! "${as_agent[@]}" opencode service get | jq -e 'has("disabled")' >/dev/null; then
	"${as_agent[@]}" opencode service set disabled true
fi
exec "${as_agent[@]}" opencode "$@"
