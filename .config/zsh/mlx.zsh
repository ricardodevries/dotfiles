mlx-update() {
  local python="$HOME/.ai/.venv/bin/python"

  "$python" -m pip install --upgrade pip || return 1
  "$python" -m pip install --upgrade --upgrade-strategy eager \
    mlx mlx-lm 'mlx-vlm[ui]' huggingface_hub || return 1
  "$python" -m pip check
}

_mlx-cache-dir() {
  local hf_home="${HF_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/huggingface}"

  printf '%s\n' "${HF_HUB_CACHE:-${HUGGINGFACE_HUB_CACHE:-$hf_home/hub}}"
}

mlx-download() {
  emulate -L zsh
  unsetopt xtrace

  if (($# != 1)) ||
    [[ ! "$1" =~ '^[[:alnum:]_][[:alnum:]_.-]*/[[:alnum:]_][[:alnum:]_.-]*$' ]]; then
    echo 'Usage: mlx-download <owner/model>' >&2
    return 1
  fi

  local hf="$HOME/.ai/.venv/bin/hf"
  local cache_dir
  cache_dir="$(_mlx-cache-dir)" || return 1

  local -x HF_TOKEN="$HF_TOKEN"
  local -x HF_HUB_DISABLE_IMPLICIT_TOKEN=0
  local -x HF_DEBUG=0

  "$hf" download "$1" --cache-dir "$cache_dir"
}

_mlx-models() {
  emulate -L zsh

  local cache_dir
  cache_dir="$(_mlx-cache-dir)" || return 1
  local repo snapshot model entry
  local -a weights snapshots entries=()

  for repo in "$cache_dir"/models--*(N/); do
    snapshots=("$repo"/snapshots/*(N/))
    if [[ -f "$repo/refs/main" ]]; then
      snapshots=("$repo/snapshots/$(<"$repo/refs/main")")
    fi

    for snapshot in "${snapshots[@]}"; do
      [[ -f "$snapshot/config.json" ]] || continue
      weights=("$snapshot"/*.safetensors(N-.))
      ((${#weights} > 0)) || continue

      model="${repo:t}"
      model="${model#models--}"
      entry="$(jq --compact-output --exit-status --arg id "${model//--//}" '
        select(type == "object" and (.model_type | type == "string")) |
        {id: $id, config: .}
      ' "$snapshot/config.json" 2>/dev/null)" || continue
      entries+=("$entry")
      break
    done
  done

  printf '%s\n' "${entries[@]}" | jq --slurp --raw-output --arg target "${1:-}" '
    def is_draft:
      .config.model_type | test("mtp|assistant|dflash|eagle|dspark"; "i");

    def family:
      ascii_downcase |
      gsub("-mtp(?=-|$)"; "") |
      sub("-(bf16|fp16|[0-9]+bit|mxfp[48])$"; "");

    def text_config: .text_config // .;

    def shape:
      text_config | {
        hidden_size,
        intermediate_size,
        num_hidden_layers,
        num_attention_heads,
        num_key_value_heads,
        head_dim,
        vocab_size,
        num_experts,
        num_experts_per_tok,
        rope_parameters,
        layer_types,
        mtp_num_hidden_layers,
        num_nextn_predict_layers
      };

    if $target == "" then
      .[] | select(is_draft | not) | .id
    else
      . as $models |
      first(.[] | select(.id == $target and (is_draft | not))) as $base |
      ($base.config | text_config) as $text |
      select(
        ($text.mtp_num_hidden_layers // $text.num_nextn_predict_layers // 0) |
        type == "number" and . > 0
      ) |
      select(
        [$text.hidden_size, $text.vocab_size, $text.num_hidden_layers] |
        all(.[]; type == "number" and . > 0)
      ) |
      $models[] |
      select(.config.model_type == ($base.config.model_type + "_mtp")) |
      select(.config.text_config.model_type == $base.config.text_config.model_type) |
      select((.id | family) == ($base.id | family)) |
      select((.config | shape) == ($base.config | shape)) |
      .id
    end
  '
}

_mlx-select-model() {
  emulate -L zsh

  local title="$1" prompt="$2" models="$3" model
  local -a menu_items=()
  local -x DIALOGRC="$HOME/Developer/dotfiles/.config/dialog/mlx.dialogrc"

  [[ -n "${4:-}" ]] && menu_items=(None "$4")
  for model in "${(@f)models}"; do
    menu_items+=("$model" "")
  done

  dialog --clear --output-fd 3 --title "$title" \
    --menu "$prompt" 0 0 12 "${menu_items[@]}" 3>&1 >/dev/tty
}

_mlx-container-url() {
  if [[ -n "$MLX_SERVER_URL" ]]; then
    printf '%s\n' "${MLX_SERVER_URL%/}"
    return 0
  fi

  local network gateway
  network="$(container network inspect default)" || return 1

  if ! gateway="$(jq --exit-status --raw-output '
    .[] |
    select(.id == "default") |
    .status.ipv4Gateway |
    select(type == "string" and length > 0)
  ' <<<"$network")"; then
    echo 'Cannot find the default container network gateway.' >&2
    return 1
  fi

  printf 'http://%s:8081\n' "$gateway"
}

_mlx-config-context() {
  # Cache refs/main identifies the snapshot: verified 2026-11-15.
  # https://huggingface.co/docs/huggingface_hub/guides/manage-cache
  local model="$1" config="$1/config.json" cache_dir repo revision

  if [[ ! -f "$config" ]]; then
    cache_dir="$(_mlx-cache-dir)" || return 1
    repo="$cache_dir/models--${model//\//--}"

    if [[ ! -f "$repo/refs/main" ]]; then
      printf 'No local config.json or cached main revision found for %s.\n' "$model" >&2
      return 1
    fi

    revision="$(<"$repo/refs/main")"
    config="$repo/snapshots/$revision/config.json"
  fi

  # Text-only models can store this at the top level instead of text_config.
  # Verified 2026-11-15: https://huggingface.co/mlx-community/gpt-oss-120b-MXFP4-Q8/raw/main/config.json
  jq --exit-status --raw-output '
    (.text_config.max_position_embeddings // .max_position_embeddings) |
    select(type == "number" and . > 0 and . == floor)
  ' "$config"
}

_mlx-model-info() {
  local server_url="$1"
  local health info model context_window

  if [[ -z "$MLX_VLM_SERVER_API_KEY" ]]; then
    echo 'Set MLX_VLM_SERVER_API_KEY before using MLX.' >&2
    return 1
  fi

  if ! health="$(curl --fail --silent --show-error --max-time 2 \
    --header @- "${server_url%/}/health" \
    <<<"Authorization: Bearer $MLX_VLM_SERVER_API_KEY")"; then
    printf 'Cannot reach MLX at %s. Check mlx-start and the API key.\n' "$server_url" >&2
    return 1
  fi

  if ! info="$(jq --exit-status --compact-output '
    select(.status == "healthy") |
    {
      model: .loaded_model,
      context_window: (.effective_context_limit // .loaded_context_size),
      configured_context_limit
    } |
    select(.model | type == "string" and length > 0)
  ' <<<"$health")"; then
    echo 'MLX did not report a ready model.' >&2
    return 1
  fi

  if [[ "$(jq --raw-output '.context_window' <<<"$info")" == null ]]; then
    model="$(jq --raw-output '.model' <<<"$info")" || return 1
    if ! context_window="$(_mlx-config-context "$model")"; then
      printf 'Cannot determine the context limit for %s from MLX or its local config.json.\n' \
        "$model" >&2
      return 1
    fi
    info="$(jq --argjson context "$context_window" \
      '.context_window = $context' <<<"$info")" || return 1
  fi

  if ! info="$(jq --exit-status --compact-output '
    def token_count: type == "number" and . > 0 and . == floor;

    select(.context_window | token_count) |
    select(
      .configured_context_limit == null or
      (.configured_context_limit | token_count)
    ) |
    .context_window = (
      [.context_window, .configured_context_limit] |
      map(select(. != null)) |
      min
    ) |
    del(.configured_context_limit)
  ' <<<"$info")"; then
    echo 'MLX reported an invalid context limit.' >&2
    return 1
  fi

  printf '%s\n' "$info"
}

mlx-start() {
  local model="${1:-}" draft_model="${2:-}" models
  local log_file="$HOME/.ai/mlx-server.log"
  local health_url="http://localhost:8081/health"
  local health
  local -A log_stat
  local -i archive_index

  if (($# > 2)); then
    echo 'Usage: mlx-start [model-or-path] [mtp-draft-model-or-path]' >&2
    return 1
  fi

  if [[ -z "$MLX_VLM_SERVER_API_KEY" ]]; then
    echo 'Set MLX_VLM_SERVER_API_KEY before running mlx-start.' >&2
    return 1
  fi

  if tmux -L mlx has-session -t '=mlx' 2>/dev/null; then
    echo "The mlx session already exists. Run: tmux -L mlx attach -t '=mlx'" >&2
    return 1
  fi

  if curl --silent --max-time 2 --output /dev/null "$health_url"; then
    printf 'A server already responds at %s. Stop it before running mlx-start.\n' "$health_url" >&2
    return 1
  fi

  if [[ -z "$model" ]]; then
    if [[ ! -t 0 || ! -t 1 ]]; then
      echo 'Use mlx-start in a terminal to pick a model, or pass a model as an argument.' >&2
      return 1
    fi

    models="$(_mlx-models)" || return 1
    if [[ -z "$models" ]]; then
      echo 'No cached main models with valid config.json and safetensors weights found. Pass a local model path to mlx-start.' >&2
      return 1
    fi

    model="$(_mlx-select-model \
      'MLX model' 'Choose an installed model:' "$models")" || return 1
    models="$(_mlx-models "$model")" || return 1
    draft_model=''

    if [[ -n "$models" ]]; then
      draft_model="$(_mlx-select-model 'MTP draft model' \
        "Matching installed MTP drafts for $model:" "$models" 'No draft model')" || return 1
      [[ "$draft_model" == None ]] && draft_model=''
    else
      printf 'No matching installed MTP draft found for %s; starting without one.\n' "$model"
    fi
  fi

  mkdir -p "${log_file:h}" || return 1

  if [[ -f "$log_file" ]]; then
    zmodload -F zsh/stat b:zstat || return 1
    zstat -H log_stat "$log_file" || return 1
    if ((log_stat[size] >= 10 * 1024 * 1024)); then
      for ((archive_index = 2; archive_index >= 1; archive_index--)); do
        if [[ -f "$log_file.$archive_index" ]]; then
          mv -f "$log_file.$archive_index" \
            "$log_file.$((archive_index + 1))" || return 1
        fi
      done
      mv -f "$log_file" "$log_file.1" || return 1
    fi
  fi

  printf '\nStarting MLX model: %s\n' "$model" >>"$log_file" || return 1

  # Keep MLX separate from interactive tmux sessions and their configuration.
  tmux -L mlx -f /dev/null new-session -d -s mlx \
    -e "MLX_VLM_SERVER_API_KEY=$MLX_VLM_SERVER_API_KEY" \
    zsh -fc '
      tmux -L mlx set-option -p remain-on-exit on || exit 1

      local -a draft_options=()
      if [[ -n "$2" ]]; then
        draft_options=(--draft-model "$2" --draft-kind mtp)
      fi

      PYTHONUNBUFFERED=1 exec "$HOME/.ai/.venv/bin/mlx_vlm.server" \
        --model "$1" \
        "${draft_options[@]}" \
        --host 0.0.0.0 \
        --port 8081 \
        --trust-remote-code \
        --enable-thinking >>"$3" 2>&1
    ' mlx-server "$model" "$draft_model" "$log_file" || return 1

  printf 'Waiting for %s. Log: %s\n' "$model" "$log_file"
  local -i deadline=$((SECONDS + 300))

  while ((SECONDS < deadline)); do
    if ! tmux -L mlx has-session -t '=mlx' 2>/dev/null ||
      [[ $(tmux -L mlx display-message -p -t '=mlx:0.0' '#{pane_dead}') == 1 ]]; then
      printf 'mlx-server exited before becoming ready. Read: %s\n' "$log_file" >&2
      return 1
    fi

    if health="$(curl --fail --silent --max-time 2 --header @- "$health_url" \
      <<<"Authorization: Bearer $MLX_VLM_SERVER_API_KEY")"; then
      if jq --exit-status --arg model "$model" \
        '.status == "healthy" and .loaded_model == $model' \
        <<<"$health" >/dev/null 2>&1; then
        printf 'MLX is ready with %s. Log: %s\n' "$model" "$log_file"
        return 0
      fi
    elif [[ $? == 22 ]]; then
      printf 'The MLX health request was rejected. Check the API key and log: %s\n' \
        "$log_file" >&2
      return 1
    fi
    sleep 2
  done

  printf 'MLX was not ready after five minutes. Check the mlx session and log: %s\n' \
    "$log_file" >&2
  return 1
}

mlx-stop() {
  local pane_dead server_pid
  local -i deadline=$((SECONDS + 60))

  if ! tmux -L mlx has-session -t '=mlx' 2>/dev/null; then
    echo 'The MLX session is not running.'
    return 0
  fi

  pane_dead="$(tmux -L mlx display-message -p -t '=mlx:0.0' '#{pane_dead}')" || return 1
  if [[ "$pane_dead" != 1 ]]; then
    server_pid="$(tmux -L mlx display-message -p -t '=mlx:0.0' '#{pane_pid}')" || return 1

    # exec makes MLX the pane process; SIGTERM requests graceful shutdown.
    kill -TERM "$server_pid" || return 1
  fi

  while ((SECONDS < deadline)); do
    pane_dead="$(tmux -L mlx display-message -p -t '=mlx:0.0' '#{pane_dead}')" || return 1
    if [[ "$pane_dead" == 1 ]]; then
      tmux -L mlx kill-session -t '=mlx'
      return $?
    fi
    sleep 1
  done

  echo 'MLX has not exited after one minute. Leaving its tmux session intact. Check ~/.ai/mlx-server.log.' >&2
  return 1
}
