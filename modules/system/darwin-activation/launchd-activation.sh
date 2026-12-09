#!/bin/bash
set -euo pipefail

if [[ "${1-}" = --run ]]; then
	activation_state=$2
	activation_label=$3
	shift 3
	if "$@"; then
		activation_result=0
	else
		activation_result=$?
	fi
	printf '%s\n' "$activation_result" >"$activation_state/result.tmp"
	/bin/mv "$activation_state/result.tmp" "$activation_state/result"
	/bin/launchctl remove "$activation_label"
	exit "$activation_result"
fi

umask 077
activation_state=$(/usr/bin/mktemp -d /private/var/tmp/nix-darwin-activation.XXXXXX)
activation_label="org.nixos.switch-system.${activation_state##*.}"
/usr/bin/touch "$activation_state/output"
exec 3<"$activation_state/output"

if ! /bin/launchctl submit -l "$activation_label" \
	-o "$activation_state/output" -e "$activation_state/output" -- \
	"$BASH" "$0" --run "$activation_state" "$activation_label" "$@"; then
	/bin/rm -rf "$activation_state"
	exit 1
fi

printf 'Activation runs independently of this terminal. Log: %s/output\n' "$activation_state"
while [[ ! -f "$activation_state/result" ]]; do
	/bin/cat <&3
	if ! activation_job=$(/bin/launchctl list "$activation_label" 2>/dev/null); then
		break
	fi
	if [[ "$activation_job" != *'"PID" ='* && "$activation_job" != *'"LastExitStatus" = 0;'* ]]; then
		break
	fi
	/bin/sleep 1
done
/bin/cat <&3

if [[ ! -f "$activation_state/result" ]]; then
	printf >&2 'Activation stopped unexpectedly. Inspect %s/output\n' "$activation_state"
	/bin/launchctl remove "$activation_label" 2>/dev/null || true
	exit 1
fi
read -r activation_result <"$activation_state/result"
if [[ "$activation_result" = 0 ]]; then
	/bin/rm -rf "$activation_state"
else
	printf >&2 'Activation failed. Log: %s/output\n' "$activation_state"
fi
exit "$activation_result"
