source "$HOME/Developer/dotfiles/.config/zsh/agents.zsh"

claude-container() {
  _agent-container claude "$@"
}

claude-container-build() {
  _agent-build claude --no-cache
}

claude-local() {
  local server_url
  server_url="$(_mlx-container-url)" || return 1
  local directory="$PWD"

  if (($# > 0)) && [[ "$1" != -* ]]; then
    directory="${1:-$PWD}"
    shift
  fi

  local info model context_window
  info="$(_mlx-model-info "$server_url")" || return 1
  model="$(jq --raw-output '.model' <<<"$info")" || return 1
  context_window="$(jq --raw-output '.context_window' <<<"$info")" || return 1

  local agent_configuration_volume=claude-local-configuration
  local -a agent_container_options=(--network default
    --env ANTHROPIC_BASE_URL --env ANTHROPIC_AUTH_TOKEN --env CLAUDE_CODE_MAX_CONTEXT_TOKENS)

  CLAUDE_CODE_MAX_CONTEXT_TOKENS="$context_window" \
  ANTHROPIC_BASE_URL="$server_url" ANTHROPIC_AUTH_TOKEN="$MLX_VLM_SERVER_API_KEY" claude-container "$directory" \
    --append-system-prompt "Communicate in concise English using a natural, consistent tone. Do not include disclaimers or apologies; avoid filler, fluff, or “as an AI”. Prioritize accuracy, clear logic, and actionable results. When uncertain, ask clarifying questions before generating a response. Prefer responses in structured formats: bullets, code + test blocks, tables where applicable. Do not use emojis. If a task requires multi-step reasoning, explicitly break it into steps. When outputting technical content (e.g., code or commands), include self-checking instructions or simple validation examples." \
    --model "$model" \
    "$@"
}
