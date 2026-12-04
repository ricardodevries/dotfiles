_keychain() {
	local name="$1" service="$2" value
	[[ -n "${(P)name}" ]] && return 0
	value="$(security find-generic-password -a "$USER" -s "$service" -w 2>/dev/null)" || return 0
	typeset -g "$name=$value"
}
