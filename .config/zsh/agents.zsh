_agent-build() {
	local agent="$1"
	shift
	local context="$DOTFILES/.agents"

	container build "$@" --tag "$agent-container:latest" \
		--file "$context/$agent/container/Containerfile" "$context"
}

_vllm-model-info() {
	local server_url="$1" models

	if ! models="$(curl --fail --silent --show-error --max-time 5 --header @- "${server_url%/}/v1/models" <<<"Authorization: Bearer $VLLM_API_KEY")"; then
		printf 'Cannot reach vLLM at %s.\n' "$server_url" >&2
		return 1
	fi

	if ! jq --exit-status --compact-output '
    first(.data[] | select(.parent == null) |
      {model: .id, context_window: .max_model_len} |
      select(.model | type == "string" and length > 0) |
      select(.context_window | type == "number" and . > 0 and . == floor))' <<<"$models"; then
		echo 'vLLM did not report a model with a context length.' >&2
		return 1
	fi
}

_agent-configure-local() {
	local model_server="$1" provider_name
	local info server_url server_api_key model context_window

	case "$model_server" in
	mlx)
		provider_name=MLX
		_keychain MLX_VLM_SERVER_API_KEY dotfiles-mlx-server-api-key
		server_url="$(_mlx-container-url)" || return 1
		info="$(_mlx-model-info "$server_url")" || return 1
		server_api_key="$MLX_VLM_SERVER_API_KEY"
		;;
	vllm)
		provider_name=vLLM
		_keychain VLLM_API_KEY dotfiles-vllm-api-key
		server_url='http://192.168.1.2:8000'
		info="$(_vllm-model-info "$server_url")" || return 1
		# Some clients require a token even when vLLM runs without authentication.
		server_api_key="${VLLM_API_KEY:-local}"
		;;
	esac

	model="$(jq --raw-output '.model' <<<"$info")" || return 1
	context_window="$(jq --raw-output '.context_window' <<<"$info")" || return 1

	local api_key_variable=MODEL_SERVER_API_KEY
	"_$agent-local-options" || return 1

	export "$api_key_variable=$server_api_key"
	agent_container_options+=(--env "$api_key_variable")
}

_agent-command() (
	emulate -L zsh
	local agent="$1"
	shift

	local -a agent_container_options=() agent_arguments=()
	local configuration_name="$agent-configuration"

	case "${1:-}" in
	--build)
		if (( $# != 1 )); then
			printf 'Usage: %s --build\n' "$agent" >&2
			return 2
		fi
		_agent-build "$agent" --no-cache
		return
		;;
	--mlx | --vllm)
		_agent-configure-local "${1#--}" || return 1
		configuration_name="$agent-local-configuration"
		shift
		;;
	esac

	local image="$agent-container:latest" directory="$PWD" images
	if [[ -n "${1:-}" && "$1" != -* && -d "$1" ]]; then
		directory="$1"
		shift
	fi

	if [[ ! -d "$DOTFILES/.agents/skills" ]]; then
		echo "Skills directory not found: $DOTFILES/.agents/skills" >&2
		return 1
	fi

	local instructions_host_file="$DOTFILES/.agents/AGENTS.md"
	local instructions_directory=/etc/agent-instructions
	local instructions_file="$instructions_directory/AGENTS.md"
	if [[ ! -f "$instructions_host_file" ]]; then
		echo "Instructions file not found: $instructions_host_file" >&2
		return 1
	fi
	if (( $+functions[_${agent}-instructions] )); then
		"_$agent-instructions" || return 1
	fi

	directory="${directory:A}"
	if [[ "$directory" == /(|bin|boot|dev|etc|home|lib|opt|proc|root|run|sbin|sys|tmp|usr|var)(|/*) ]]; then
		printf 'Cannot mount %s because it would hide system files in the container.\n' "$directory" >&2
		return 1
	fi

	local configuration_directory="/home/$agent/.$agent"
	local skills_directory="$configuration_directory/skills"
	if [[ "$agent" == (codex|opencode) ]]; then
		skills_directory="/home/$agent/.agents/skills"
	fi

	local state_directory="${AGENT_STATE_DIRECTORY:-$HOME/.local/share/agents}"
	local configuration_host_directory="$state_directory/$configuration_name"
	# VirtioFS can refuse chown on the mount root. Only the host user can traverse its parent.
	(umask 077; mkdir -p "$configuration_host_directory") || return 1
	chmod 700 "$state_directory" && chmod 777 "$configuration_host_directory" || return 1

	local lock_file="$configuration_host_directory.lock" lock_descriptor
	zmodload zsh/system || return 1
	local owner_pid=$sysparams[pid]
	: >>"$lock_file" || return 1
	if ! zsystem flock -t 0 -f lock_descriptor "$lock_file" 2>/dev/null; then
		printf 'Another %s container is using %s. Close it before starting a new one.\n' \
			"$agent" "$configuration_host_directory" >&2
		return 1
	fi

	images="$(container image list --quiet)" || return 1
	if ! grep -Fxq -- "$image" <<<"$images"; then
		_agent-build "$agent" >&2 || return 1
	fi

	# The name still guards this state if the launcher dies before the guest exits.
	local -A state_stat
	zmodload -F zsh/stat b:zstat && zstat -H state_stat "$configuration_host_directory" || return 1
	local container_name="$agent-$state_stat[device]-$state_stat[inode]"

	local -a container_options=(--interactive "${agent_container_options[@]}")
	if [[ -n "$AGENT_CONTAINER_CPUS" ]]; then
		container_options+=(--cpus "$AGENT_CONTAINER_CPUS")
	fi
	if [[ -t 0 && -t 1 ]]; then
		container_options+=(--tty)
	fi

	local field value
	for field in name email; do
		value="$(git -C "$directory" config --get "user.$field" 2>/dev/null)" && [[ -n "$value" ]] || continue

		container_options+=(
			--env "GIT_AUTHOR_${(U)field}=$value"
			--env "GIT_COMMITTER_${(U)field}=$value"
		)
	done

	local -a sidecars=()
	{
		mcp-prune
		_mcp-start || print -u2 'SearXNG is unavailable. Continuing without local search.'

		container run --rm "${container_options[@]}" \
			--name "$container_name" \
			--label "dotfiles.agent=$owner_pid" \
			--init \
			--memory 8g \
			--ssh \
			--env TERM \
			--env COLORTERM \
			--volume "$configuration_host_directory:$configuration_directory" \
			--volume "$DOTFILES/.agents/skills:${skills_directory}:ro" \
			--volume "${instructions_host_file}:${instructions_file}:ro" \
			--volume "$directory:$directory" \
			--workdir "$directory" \
			"$image" "${agent_arguments[@]}" "$@"
	} always {
		if (( ${#sidecars} )); then
			container delete --force "${sidecars[@]}" >/dev/null
		fi
	}
)

_mcp-ready-url() {
	local name="$1" port="$2" health="$3" ip url
	local -i deadline=$((SECONDS + 60))
	while (( SECONDS < deadline )); do
		ip="$(container inspect "$name" | jq -er '
			.[0].status | select(.state == "running") | .networks[0].ipv4Address // empty | split("/")[0]
		')"
		url="http://${ip}:$port"
		if [[ -n "$ip" ]] && curl --fail --silent --max-time 2 "$url/$health" >/dev/null; then
			print -r -- "$url"
			return
		fi
		sleep 1
	done
	printf '%s did not become ready.\n' "$name" >&2
	return 1
}

_mcp-start() {
	local search="searxng-$owner_pid" bridge="mcp-searxng-$owner_pid" search_url bridge_url servers
	local -x SEARXNG_SECRET
	SEARXNG_SECRET="$(openssl rand -hex 32)" || return 1
	container run --detach --name "$search" --label "dotfiles.mcp=$owner_pid" \
		--env FORCE_OWNERSHIP=false --env SEARXNG_SECRET \
		--volume "$DOTFILES/.agents/mcp/searxng:/etc/searxng:ro" \
		docker.io/searxng/searxng:latest >/dev/null || return 1
	sidecars+=("$search")
	search_url="$(_mcp-ready-url "$search" 8080 healthz)" || return 1
	if [[ "$agent" == opencode ]]; then
		container_options+=(--env "SEARXNG_URL=$search_url")
		return 0
	fi

	container run --detach --name "$bridge" --label "dotfiles.mcp=$owner_pid" \
		--env "SEARXNG_URL=$search_url" --env MCP_HTTP_HOST=0.0.0.0 \
		--env MCP_HTTP_PORT=3000 --env MCP_RATE_INIT_MAX=300 \
		docker.io/isokoliuk/mcp-searxng:latest >/dev/null || return 1
	sidecars+=("$bridge")
	bridge_url="$(_mcp-ready-url "$bridge" 3000 health)" || return 1
	servers="$(jq -cn --arg url "$bridge_url/mcp" '{searxng: $url}')" || return 1
	container_options+=(--env "MCP_SERVERS=$servers")
}

mcp-prune() {
	local containers owners line id shell
	local -a ids=()
	containers="$(container ls --all --format json)" || return 1
	owners="$(jq --raw-output '
    [.[] | select(.status.state == "running") | .configuration.labels["dotfiles.agent"] // empty] as $active |
    .[] |
    .configuration.labels["dotfiles.mcp"] as $owner |
    select($owner != null and ($active | index($owner)) == null) |
    "\(.configuration.id) \($owner)"
  ' <<<"$containers")" || return 1

	for line in ${(f)owners}; do
		read -r id shell <<<"$line"
		if [[ "$shell" == <1-> ]] && ! kill -0 "$shell" 2>/dev/null; then
			ids+=("$id")
		fi
	done

	if ((${#ids[@]} > 0)); then
		container delete --force "${ids[@]}" >/dev/null
	fi
}
