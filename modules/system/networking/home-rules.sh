status_path=$1
expected_profile=$2
user=$3
pin_path=$4
if [[ -z $expected_profile && -f $pin_path ]]; then
	read -r expected_profile <"$pin_path" || exit 0
	[[ $expected_profile =~ ^[[:xdigit:]]{64}$ ]] || exit 0
fi
[[ -f $status_path && ! -L $status_path ]] || exit 0
[[ $(/usr/bin/stat -f %u "$status_path") == "$(/usr/bin/id -u "$user")" ]] || exit 0
modified=$(/usr/bin/stat -f %m "$status_path") || exit 0
age=$(($(date +%s) - modified))
((age >= 0 && age <= 3)) || exit 0
read -r interface profile extra <"$status_path" || exit 0
[[ $interface =~ ^en[0-9]+$ && $profile =~ ^[[:xdigit:]]{64}$ && -z $extra ]] || exit 0
[[ -z $expected_profile || $profile == "$expected_profile" ]] || exit 0

airport=$(printf 'show State:/Network/Interface/%s/AirPort\n' "$interface" | /usr/sbin/scutil) || exit 0
link=$(printf 'show State:/Network/Interface/%s/Link\n' "$interface" | /usr/sbin/scutil) || exit 0
[[ $(printf '%s\n' "$airport" | /usr/bin/awk '$1 == "ProfileID" { print $3 }') == "$profile" ]] || exit 0
[[ $(printf '%s\n' "$airport" | /usr/bin/awk '$1 == "Busy" { print $3 }') == FALSE ]] || exit 0
[[ $(printf '%s\n' "$airport" | /usr/bin/awk '$1 == "Power" && $2 == "Status" { print $4 }') == TRUE ]] || exit 0
[[ $(printf '%s\n' "$link" | /usr/bin/awk '$1 == "Active" { print $3 }') == TRUE ]] || exit 0
address=$(/sbin/ifconfig "$interface" inet | /usr/bin/awk '$1 == "inet" { print $2; exit }') || exit 0
[[ $address =~ ^192\.168\.86\.[0-9]{1,3}$ ]] || exit 0

if [[ -z $expected_profile ]]; then
	/usr/bin/install -d -m 0700 "$(dirname "$pin_path")" || exit 0
	temporary=$(/usr/bin/mktemp "${pin_path}.XXXXXXXX") || exit 0
	if ! printf '%s\n' "$profile" >"$temporary" || ! mv -f "$temporary" "$pin_path"; then
		rm -f "$temporary"
		exit 0
	fi
fi

printf 'pass in quick on %s inet from 192.168.86.0/24 to %s flags any keep state (if-bound) label "nix-home-lan"\n' "$interface" "$address"
printf 'pass in quick on %s inet proto udp from 192.168.86.0/24 to { 192.168.86.255, 255.255.255.255, 224.0.0.0/4 } keep state (if-bound) label "nix-home-lan"\n' "$interface"
printf 'pass in quick on %s inet6 from (%s:network) to any flags any keep state (if-bound) label "nix-home-lan"\n' "$interface" "$interface"
