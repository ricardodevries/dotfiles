#!/bin/sh
set -u

REVAMPED_LIB="$HOME/.config/tmux/plugins/tmux-network-revamped/lib"
. "$REVAMPED_LIB/network.sh" || exit 1

# Supply aggregate counters to network-revamped's sampler and formatter.
export NETWORK_REVAMPED_INTERFACE=all

interface_snapshot() {
	if revamped_is_macos; then
		netstat -ibn | awk '
			$3 ~ /^<Link#[0-9]+>$/ && NF >= 10 &&
			    $(NF-4) ~ /^[0-9]+$/ && $(NF-1) ~ /^[0-9]+$/ {
				print $3, $(NF-4), $(NF-1)
			}'
	else
		awk '$1 ~ /:$/ && $2 ~ /^[0-9]+$/ && $10 ~ /^[0-9]+$/ { print $1, $2, $10 }' /proc/net/dev
	fi
}

network_revamped_counters() {
	NETWORK_REVAMPED_RX= NETWORK_REVAMPED_TX=
	counters="$(interface_snapshot | paste -sd ' ' -)"
	[ -n "$counters" ] || return 0
	previous_counters="$(revamped_tmux_get @net_revamped_interface_counters)"

	deltas="$(awk -v previous="$previous_counters" -v current="$counters" '
		BEGIN {
			old_count = split(previous, old, " ")
			for (i = 1; i <= old_count; i += 3) {
				rx[old[i]] = old[i+1]
				tx[old[i]] = old[i+2]
			}

			count = split(current, new, " ")
			for (i = 1; i <= count; i += 3) {
				name = new[i]
				if (!(name in rx)) continue
				if (new[i+1] >= rx[name]) down += new[i+1] - rx[name]
				if (new[i+2] >= tx[name]) up += new[i+2] - tx[name]
			}
			printf "%.0f %.0f\n", down, up
		}')" || return 1

	# Accumulate per-interface deltas so added or removed interfaces do not spike.
	network_revamped_number "${NETWORK_REVAMPED_S_rx_raw:-}" 0
	NETWORK_REVAMPED_RX=$((NETWORK_REVAMPED_NUMBER + ${deltas% *}))
	network_revamped_number "${NETWORK_REVAMPED_S_tx_raw:-}" 0
	NETWORK_REVAMPED_TX=$((NETWORK_REVAMPED_NUMBER + ${deltas#* }))
	network_revamped_store interface_counters "$counters"
}

network_revamped_status speed
