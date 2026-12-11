#!/bin/bash

# Keep daemon reloads in the system domain while activation uses the GUI context.
system_launchctl() {
	local target=${!#} label
	case "$1:$target" in
	load:/Library/LaunchDaemons/*.plist)
		label=${target##*/}
		command launchctl enable "system/${label%.plist}" || return
		command launchctl bootstrap system "$target"
		;;
	unload:/Library/LaunchDaemons/*.plist)
		command launchctl bootout system "$target"
		;;
	*) command launchctl "$@" ;;
	esac
}
