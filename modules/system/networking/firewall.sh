anchor=com.apple/000.nixos-workstation
rules=/etc/pf.anchors/nixos-workstation
state=/var/run/nixos-workstation-firewall

/usr/bin/install -d -m 0700 "$state"
rendered=$(/usr/bin/mktemp "$state/rules.XXXXXXXX")
temporary=$(/usr/bin/mktemp "$state/token.XXXXXXXX")
trap 'rm -f "$rendered" "$temporary"' EXIT
tailnet=$(workstation-tailnet-rules)
home=$(workstation-home-rules "$home_status_path" "$home_wifi_profile" "$workstation_user" "$home_wifi_pin")
TAILNET_RULES="$tailnet" HOME_RULES="$home" /usr/bin/awk '
    $0 == "# Tailscale input rules" { print ENVIRON["TAILNET_RULES"]; next }
    $0 == "# Home Wi-Fi input rules" { print ENVIRON["HOME_RULES"]; next }
    { print }
' "$rules" >"$rendered"

if ! main_rules=$(/sbin/pfctl -sr 2>/dev/null); then
	printf >&2 'Unable to read the current PF ruleset.\n'
	exit 1
fi
if [[ -s "$state/token" ]] &&
	/usr/bin/cmp -s "$rendered" "$state/rules" &&
	printf '%s\n' "$main_rules" | /usr/bin/grep -F 'anchor "com.apple/*"' >/dev/null &&
	/sbin/pfctl -s info 2>/dev/null | /usr/bin/grep '^Status: Enabled' >/dev/null &&
	/sbin/pfctl -a "$anchor" -sr 2>/dev/null | /usr/bin/grep -F 'label "nix-deny-inbound"' >/dev/null; then
	exit 0
fi

/sbin/pfctl -n -a "$anchor" -f "$rendered"
if ! printf '%s\n' "$main_rules" | /usr/bin/grep -Fq 'anchor "com.apple/*"'; then
	if [[ -n "$main_rules" || -n "$(/sbin/pfctl -sn)" ]]; then
		printf >&2 'The existing PF ruleset has no Apple anchor; refusing to replace it.\n'
		exit 1
	fi
	/sbin/pfctl -f /etc/pf.conf
fi
/sbin/pfctl -a "$anchor" -f "$rendered"
if [[ -f "$state/rules" ]]; then
	previous_home=$(/usr/bin/grep 'label "nix-home-lan"' "$state/rules" || true)
	if [[ -n $previous_home && $previous_home != "$home" ]]; then
		interface=$(printf '%s\n' "$previous_home" | /usr/bin/awk 'NR == 1 { print $5 }')
		if [[ $interface =~ ^en[0-9]+$ ]]; then
			/sbin/pfctl -i "$interface" -F states
		fi
	fi
else
	/sbin/pfctl -k 192.168.86.0/24
fi

previous=''
if [[ -f "$state/token" ]]; then
	previous=$(cat "$state/token")
fi
enabled=$(/sbin/pfctl -E 2>&1)
printf '%s\n' "$enabled" | /usr/bin/awk '/Token :|Token:/ {print $NF}' >"$temporary"
[[ -s "$temporary" ]]
mv -f "$temporary" "$state/token"
mv -f "$rendered" "$state/rules"
if [[ -n "$previous" ]]; then
	/sbin/pfctl -X "$previous" || printf >&2 'The previous PF enable reference was already released.\n'
fi
