: "${rex_hostname:?}"
rex server run --config /etc/rex/init.lua --tailscale --tailscale-hostname "$rex_hostname" &
server_pid=$!

# Forward service-manager shutdown to Rex so it saves its sessions.
stop_server() {
	kill -TERM "$server_pid" 2>/dev/null || true
	wait "$server_pid" 2>/dev/null || true
}
trap stop_server EXIT
trap 'exit 0' TERM INT

# Rex exposes outbound Tailscale only through its local API, after startup.
enable_outbound() {
	for ((attempt = 0; attempt < 30; attempt++)); do
		kill -0 "$server_pid" 2>/dev/null || return 1
		if rex --autostart=false server tailscale on --outbound --json >/dev/null 2>&1; then
			return 0
		fi
		sleep 1
	done
	return 1
}

enable_outbound
wait "$server_pid"
