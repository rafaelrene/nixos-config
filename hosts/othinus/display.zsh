set -euo pipefail
zmodload zsh/zselect

panel_on() {
	local dpms
	for dpms in /sys/class/drm/card*-eDP-1/dpms(N); do
		[[ -r "$dpms" && "$(<"$dpms")" == On ]] && return 0
	done
	return 1
}

# DPMS keeps the desktop available to screen capture even when the panel sleeps.
watch_display() {
	while true; do
		zselect -t 100 || true
		if panel_on; then
			niri msg action power-off-monitors
		fi
	done
}

wake_display() {
	systemctl --user stop display-sleep.service
	for attempt in {1..3}; do
		if ((attempt > 1)); then
			niri msg action power-off-monitors
		fi
		niri msg action power-on-monitors
		for _poll in {1..20}; do
			if panel_on; then
				brightnessctl --class=backlight set 100%
				return
			fi
			zselect -t 10 || true
		done
	done
	echo "Internal display did not power on" >&2
	return 1
}

action=${1:-schedule}
if [[ "$action" == watch ]]; then
	watch_display
fi

zmodload zsh/system
override=$XDG_RUNTIME_DIR/othinus-display-override
: >>"$override.lock"
zsystem flock "$override.lock"

case "$(date +%H)" in
2[1-3])
	scheduled=off
	next="tomorrow 10:00"
	;;
0[0-9])
	scheduled=off
	next="10:00"
	;;
*)
	scheduled=on
	next="21:00"
	;;
esac

boundary=$(date -d "$next" +%s)
if [[ "$action" == schedule ]]; then
	action=$scheduled
	if [[ -f "$override" ]] && read -r expires manual <"$override" && [[ "$expires" == "$boundary" ]]; then
		action=$manual
	fi
fi

case "$action" in
on) wake_display ;;
off)
	brightnessctl --class=backlight --min-value=0 set 0
	niri msg action power-off-monitors
	systemctl --user start display-sleep.service
	;;
*) exit 1 ;;
esac

if [[ "$action" == "$scheduled" ]]; then
	rm -f "$override"
else
	echo "$boundary $action" >"$override"
fi
