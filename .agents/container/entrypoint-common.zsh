as_agent=(setpriv --reuid="$agent" --regid="$agent" --init-groups)

if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then
	chown "$agent" "$SSH_AUTH_SOCK" || true
fi

"${as_agent[@]}" git config --global --add safe.directory "$PWD"
