_agent-build() {
  local agent="$1"
  shift
  local dotfiles="$HOME/Developer/dotfiles"
  local context="$dotfiles/.$agent/container"

  container build "$@" -t "$agent-container" \
    -f "$context/Containerfile" "$context"
}

_agent-container() {
  local agent="$1"
  shift
  local dotfiles="$HOME/Developer/dotfiles"
  local directory="$PWD"
  if (($# > 0)) && [[ "$1" != -* ]]; then
    directory="${1:-$PWD}"
    shift
  fi

  if [[ ! -d "$directory" ]]; then
    echo "Usage: $agent-container [directory] [$agent-args...]" >&2
    return 1
  fi
  if [[ ! -f "$dotfiles/.agents/AGENTS.md" ]]; then
    echo "Global instructions file not found: $dotfiles/.agents/AGENTS.md" >&2
    return 1
  fi
  if [[ ! -d "$dotfiles/.agents/skills" ]]; then
    echo "Skills directory not found: $dotfiles/.agents/skills" >&2
    return 1
  fi

  if ! container image inspect "$agent-container" >/dev/null 2>&1; then
    _agent-build "$agent" || return 1
  fi

  local configuration_directory="/home/$agent/.$agent"
  local skills_directory="$configuration_directory/skills"
  local instructions_file="$configuration_directory/CLAUDE.md"
  if [[ "$agent" == codex ]]; then
    skills_directory="/home/codex/.agents/skills"
    instructions_file="$configuration_directory/AGENTS.md"
  fi

  local -a container_options=(--interactive)
  if ((${#agent_container_options[@]} > 0)); then
    container_options+=("${agent_container_options[@]}")
  fi
  if [[ -t 0 && -t 1 ]]; then
    container_options+=(--tty)
  fi

  container run --rm "${container_options[@]}" \
    --memory 4G \
    --env TERM \
    --env COLORTERM \
    --volume "${agent_configuration_volume:-$agent-configuration}:$configuration_directory" \
    --volume "$dotfiles/.agents/skills:${skills_directory}:ro" \
    --volume "$dotfiles/.agents/AGENTS.md:${instructions_file}:ro" \
    --volume "${directory:A}:/data" \
    "$agent-container" "$@"
}
