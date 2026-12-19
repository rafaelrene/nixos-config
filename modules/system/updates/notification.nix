{ config, lib, ... }:
{
  options.features.updates.notify = lib.mkOption {
    type = lib.types.functionTo lib.types.package;
    description = "Report update failures, password prompts and the final ns result on Darwin and Linux.";
  };
  config.features.updates.notify =
    { pkgs }:
    let
      darwin = pkgs.stdenv.hostPlatform.isDarwin;
    in
    config.features.shell.application {
      inherit pkgs;
      name = "notify-update";
      runtimeInputs = lib.optionals (!darwin) [ pkgs.coreutils ];
      text =
        if darwin then
          ''
            # Ghostty desktop notifications use its authorized macOS banner permission and focus the tab.
            if [[ ''${TERM_PROGRAM-} == ghostty ]] && { true >/dev/tty; } 2>/dev/null; then
              title=$1
              case "$2" in
                attention) title="$1 — Password required" ;;
                error) title="$1 — Failed" ;;
              esac
              clean_title=$(printf '%s' "$title" | /usr/bin/tr ';\000-\037\177' ' ')
              clean_body=$(printf '%s' "$3" | /usr/bin/tr ';\000-\037\177' ' ')
              printf '\033]777;notify;%s;%s\033\134' "$clean_title" "$clean_body" >/dev/tty
              exit 0
            fi
            output=$(/usr/bin/osascript ${./notify.applescript} "$@" 2>&1) || {
              status=$?
              printf '%s\n' "$output" >&2
              exit "$status"
            }
          ''
        else
          ''
            export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$(id -u)/bus}"
            urgency=normal
            if [[ "$2" == error || "$2" == attention ]]; then urgency=critical; fi
            exec ${pkgs.libnotify}/bin/notify-send --urgency="$urgency" "$1" "$3"
          '';
    };
}
