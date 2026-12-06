services=$(/usr/sbin/scutil --nc list) || exit 0
service=$(printf '%s\n' "$services" | /usr/bin/awk '$1 == "*" && $2 == "(Connected)" && $4 == "VPN" && $5 == "(io.tailscale.ipn.macsys)" { print $3 }')
[[ $service =~ ^[[:xdigit:]-]{36}$ ]] || exit 0

for family in IPv4 IPv6; do
	info=$(printf 'show State:/Network/Service/%s/%s\n' "$service" "$family" | /usr/sbin/scutil) || continue
	interface=$(printf '%s\n' "$info" | /usr/bin/awk '$1 == "InterfaceName" { print $3 }')
	address=$(printf '%s\n' "$info" | /usr/bin/awk '$1 == "Addresses" { addresses = 1; next } addresses && $1 == "0" { print $3; exit }')
	[[ $interface =~ ^utun[0-9]+$ ]] || continue

	case "$family" in
	IPv4)
		[[ $address =~ ^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || continue
		af=inet
		;;
	IPv6)
		[[ $address =~ ^fd7a:115c:a1e0:[[:xdigit:]:]+$ ]] || continue
		af=inet6
		;;
	esac
	printf 'block in quick on %s %s from <nix_tailnet> to ! (%s)\n' "$interface" "$af" "$interface"
	printf 'pass in quick on %s %s from <nix_tailnet> to %s flags any keep state (if-bound) label "nix-tailnet"\n' "$interface" "$af" "$address"
done
