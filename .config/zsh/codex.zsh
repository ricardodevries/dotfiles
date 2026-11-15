source "$HOME/Developer/dotfiles/.config/zsh/agents.zsh"

codex-container() {
  _agent-container codex "$@"
}

codex-container-build() {
  _agent-build codex --no-cache
}

codex-local() {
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

  local agent_configuration_volume=codex-local-configuration
  local -a agent_container_options=(--network default --env MLX_VLM_SERVER_API_KEY)

  MLX_VLM_SERVER_API_KEY="$MLX_VLM_SERVER_API_KEY" codex-container "$directory" \
    --no-daemon \
    --model "$model" \
    --config "model_context_window=$context_window" \
    --config model_reasoning_effort=medium \
    --config model_provider=mlx \
    --config model_providers.mlx.name=MLX \
    --config "model_providers.mlx.base_url=${server_url%/}/v1" \
    --config model_providers.mlx.wire_api=responses \
    --config model_providers.mlx.env_key=MLX_VLM_SERVER_API_KEY \
    "$@"
}
