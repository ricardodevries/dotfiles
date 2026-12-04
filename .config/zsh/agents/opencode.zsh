opencode() {
	_agent-command opencode "$@"
}

_opencode-local-options() {
	local configuration

	configuration="$(jq --null-input --compact-output \
		--arg provider "$model_server" \
		--arg name "$provider_name" \
		--arg url "${server_url%/}/v1" \
		--arg key "$api_key_variable" \
		--arg model "$model" \
		--argjson context "$context_window" \
		'{
      model: ($provider + "/" + $model),
      providers: {
        ($provider): {
          name: $name,
          env: [$key],
          package: "@opencode/ai/providers/openai-compatible",
          settings: {baseURL: $url},
          models: {($model): {limit: {context: $context}}}
        }
      }
    }')" || return 1
	agent_container_options+=(--env "OPENCODE_CONFIG_CONTENT=$configuration")
}
