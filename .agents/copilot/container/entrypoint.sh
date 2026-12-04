#!/bin/zsh
set -eu

agent=copilot
source /usr/local/share/agent/entrypoint-common.zsh

if [[ -n "${MODEL_SERVER_URL:-}" ]]; then
	export COPILOT_PROVIDERS_CONFIG=/etc/copilot-providers.json
	jq --null-input \
		--arg name "$MODEL_SERVER_NAME" \
		--arg url "${MODEL_SERVER_URL%/}/v1" \
		--arg model "$MODEL_SERVER_MODEL" \
		--argjson context "$MODEL_SERVER_CONTEXT_WINDOW" \
		'{
		  providers: [{name: $name, type: "openai", baseUrl: $url, apiKeyCommand: "printenv MODEL_SERVER_API_KEY"}],
		  models: [{id: $model, provider: $name, maxPromptTokens: $context, maxContextWindowTokens: $context}]
		}' >"$COPILOT_PROVIDERS_CONFIG"
	chmod 644 "$COPILOT_PROVIDERS_CONFIG"
fi

export COPILOT_ALLOW_ALL=true
mcp_options=()
if [[ -n "${MCP_SERVERS:-}" ]]; then
	mcp_config="$(jq --compact-output '{mcpServers: map_values({type: "http", url: ., tools: ["*"]})}' <<<"$MCP_SERVERS")"
	mcp_options=(--additional-mcp-config "$mcp_config")
fi

exec "${as_agent[@]}" /usr/local/bin/copilot --allow-all "${mcp_options[@]}" "$@"
