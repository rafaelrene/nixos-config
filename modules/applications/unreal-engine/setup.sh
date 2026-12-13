#!/usr/bin/env bash
umask 077
app=${UE_ROOT##*/}
version=${app#UE_}
engine="$UE_ROOT/Engine"
editor="$engine/Binaries/Mac/UnrealEditor.app"
state=${LEGENDARY_CONFIG_PATH:-${XDG_CONFIG_HOME:-$HOME/.config}/legendary}
resume="$state/tmp/$app.resume"

progress() {
	if [[ -n ${NS_PROGRESS-} ]]; then
		printf '%s\t%s\n' "$1" "${2-}" >>"$NS_PROGRESS" || true
	fi
}

fail() {
	echo "Failed: $1." >&2
	if [[ -n ${NS_FAILURE_FILE-} ]]; then
		printf '%s\n' "$1" >"$NS_FAILURE_FILE"
	fi
	exit 1
}

ready() {
	[[ ! -e $resume && -f $engine/Build/InstalledBuild.txt &&
		-x $editor/Contents/MacOS/UnrealEditor && -x $engine/Build/BatchFiles/Mac/Build.sh &&
		-f $engine/Binaries/DotNET/UnrealBuildTool/UnrealBuildTool.dll ]] &&
		jq -e --arg version "$version" '"\(.MajorVersion).\(.MinorVersion)" == $version' "$engine/Build/Build.version" >/dev/null
}

# Keep Epic's one-time code off the screen, command line and ns log.
sign_in() (
	{ exec 3<>/dev/tty; } 2>/dev/null || exit 1
	exec <&3 >&3 2>&1
	terminal=$(stty -g) || exit 1
	trap 'stty "$terminal"; echo' EXIT
	stty -echo || exit 1
	legendary auth --disable-webview
)

# Legendary reuses an existing installation's platform and path even with explicit flags.
read_installation() {
	local game
	game=$(legendary list-installed --json | jq -c --arg app "$app" --arg root "$UE_ROOT" '
		.[] | select(.app_name == $app) |
		if .platform == "Mac" and .install_path == $root then .
		else error("Another Legendary installation already owns " + $app) end') ||
		fail "checking Legendary's $app installation"
	installed=$(jq -r '.version' <<<"$game")
	mapfile -t tags < <(jq -r '.install_tags[]?' <<<"$game")
}

mac_release() {
	legendary list --include-ue --platform Mac --json | jq -r --arg app "$app" '
		.[] | select(.app_name == $app and .asset_infos.Mac.namespace == "ue") |
		.asset_infos.Mac.build_version // empty'
}

# The empty tag selects the core editor and C++ tools. Keep the installed components on updates.
download() {
	local tag options=()
	if [[ -n $installed ]]; then
		options+=(--update-only)
	else
		tags=('' templates)
	fi
	for tag in "${tags[@]}"; do options+=(--install-tag "$tag"); done
	legendary -y install "$app" --platform Mac --base-path "${UE_ROOT%/*}" --game-folder "$app" \
		--skip-dlcs "${options[@]}"
}

echo "Checking Unreal Engine $version at $UE_ROOT..."
if ! ready || [[ ${NS_UPGRADE:-false} == true ]]; then
	read_installation
	if [[ -z $installed && -e $UE_ROOT && ! -e $resume ]]; then
		fail "Unreal Engine directory already exists outside Legendary at $UE_ROOT"
	fi
	progress detail 'Checking Epic releases'
	if [[ ! -s $state/user.json ]] || ! release=$(mac_release); then
		[[ ! -s $state/user.json ]] || fail "checking Epic releases for $app"
		progress pause
		sign_in || fail "Epic sign-in (run ns in a terminal)"
		progress detail 'Checking Epic releases'
		release=$(mac_release) || fail "checking Epic sign-in and releases for $app"
	fi
	[[ -n $release ]] || fail "$app for Mac unavailable (check Unreal Engine access with Epic)"
	if [[ $installed != "$release" ]] || ! ready; then
		if /usr/bin/pgrep -x UnrealEditor >/dev/null; then
			fail "close Unreal Editor before updating $app"
		fi
		progress detail "Installing $version"
		download || fail "downloading $app (rerun ns to resume)"
		read_installation
		if [[ $installed != "$release" ]] || ! ready; then
			fail "verifying $app (rerun ns to resume)"
		fi
		service="gui/$UID/$DESKTOP_SESSION_SERVICE"
		if /bin/launchctl print "$service" >/dev/null 2>&1; then
			/bin/launchctl kickstart "$service"
		fi
	fi
fi
