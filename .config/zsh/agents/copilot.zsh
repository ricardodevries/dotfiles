copilot() {
	_agent-command copilot "$@"
}

_copilot-instructions() {
	instructions_file="$instructions_directory/dotfiles.instructions.md"
	agent_container_options+=(--env "COPILOT_CUSTOM_INSTRUCTIONS_DIRS=$instructions_directory")
}

_copilot-local-options() {
	agent_container_options=(
		--env COPILOT_OFFLINE=true
		--env "MODEL_SERVER_NAME=$model_server"
		--env "MODEL_SERVER_URL=$server_url"
		--env "MODEL_SERVER_MODEL=$model"
		--env "MODEL_SERVER_CONTEXT_WINDOW=$context_window"
	)

	agent_arguments=(
		--model "$model_server/$model"
	)
}
