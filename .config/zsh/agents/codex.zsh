codex() {
	_agent-command codex "$@"
}

_codex-local-options() {
	agent_arguments=(
		--model "$model"
		--config "model_context_window=$context_window"
		--config model_reasoning_effort=medium
		--config "model_provider=$model_server"
		--config "model_providers.$model_server.name=$provider_name"
		--config "model_providers.$model_server.base_url=${server_url%/}/v1"
		--config "model_providers.$model_server.wire_api=responses"
		--config "model_providers.$model_server.env_key=$api_key_variable"
	)
}
