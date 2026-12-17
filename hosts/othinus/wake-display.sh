# Niri can fail to clear the black ramp after dimming stops. A zero LUT
# property on the panel's active CRTC means the default colors are restored.
gamma_restored() {
	local panel=$1 card
	card=${panel##*/}
	drm_info -j "/dev/dri/${card%-eDP-1}" |
		jq -e --argjson id "$(<"$panel/connector_id")" '
			.[] |
			(.connectors[] | select(.id == $id) | .properties.CRTC_ID.value) as $crtc |
			.crtcs[] | select(.id == $crtc) |
			.properties.ACTIVE.value == 1 and .properties.GAMMA_LUT.raw_value == 0
		' >/dev/null
}

# wl-gammactl holds neutral colors until timeout. Verify the resulting
# hardware state even if Niri rejects the request during wake.
restore_gamma() {
	local panel=$1
	for attempt in {0..3}; do
		if ((attempt > 0)); then
			echo "Retrying internal display gamma reset ($attempt/3)" >&2
			timeout 0.5s wl-gammactl -b 1 || true
		fi
		sleep 0.1
		if gamma_restored "$panel"; then
			return 0
		fi
	done
	echo "Internal display gamma did not reset" >&2
	return 1
}

for _attempt in {1..3}; do
	niri msg action power-on-monitors
	for _poll in {1..20}; do
		for panel in /sys/class/drm/card*-eDP-1; do
			if [[ -r "$panel/dpms" && "$(<"$panel/dpms")" == On ]]; then
				systemctl --user stop display-dimming.service
				brightnessctl --class=backlight set 100%
				restore_gamma "$panel"
				exit 0
			fi
		done
		sleep 0.1
	done
	niri msg action power-off-monitors
done
echo "Internal display did not power on" >&2
exit 1
