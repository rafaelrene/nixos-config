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
