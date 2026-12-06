home_ssid=$1
profiles=$(nmcli -t -f UUID,TYPE connection show)
matches=()
wifi_profiles=()

while IFS=: read -r uuid type; do
	[[ $type == 802-11-wireless ]] || continue
	wifi_profiles+=("$uuid")
	ssid=$(nmcli --escape no -g 802-11-wireless.ssid connection show uuid "$uuid") || continue
	security=$(nmcli -g 802-11-wireless-security.key-mgmt connection show uuid "$uuid") || continue
	if [[ $ssid == "$home_ssid" && ($security == wpa-psk || $security == sae) ]]; then
		matches+=("$uuid")
	fi
done <<<"$profiles"

for uuid in "${wifi_profiles[@]}"; do
	zone=$(nmcli -g connection.zone connection show uuid "$uuid") || continue
	if [[ ${#matches[@]} == 1 && $uuid == "${matches[0]}" ]]; then
		[[ $zone == home-lan ]] || nmcli connection modify uuid "$uuid" connection.zone home-lan
	elif [[ $zone == home-lan ]]; then
		nmcli connection modify uuid "$uuid" connection.zone ""
	fi
done
