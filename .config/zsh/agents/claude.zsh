claude() {
	_agent-command claude "$@"
}

_claude-instructions() {
	instructions_file=/etc/claude-code/CLAUDE.md
}

_claude-local-options() {
	api_key_variable=ANTHROPIC_AUTH_TOKEN

	agent_container_options=(
		--env "ANTHROPIC_BASE_URL=$server_url"
		--env "ANTHROPIC_MODEL=$model"
		--env "CLAUDE_CODE_MAX_CONTEXT_TOKENS=$context_window"
		--env "ANTHROPIC_DEFAULT_OPUS_MODEL=$model"
		--env "ANTHROPIC_DEFAULT_SONNET_MODEL=$model"
		--env "ANTHROPIC_DEFAULT_HAIKU_MODEL=$model"
		--env "ANTHROPIC_DEFAULT_FABLE_MODEL=$model"
	)
}
