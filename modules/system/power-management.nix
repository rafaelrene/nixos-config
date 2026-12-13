{
  flake.modules = {
    nixos.power-management =
      { lib, ... }:
      {
        options.workstation.power.dmsSettings = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.oneOf [
              lib.types.bool
              lib.types.int
              lib.types.str
            ]
          );
          description = "Power profiles and idle timers applied to DMS.";
        };

        config = {
          services = {
            power-profiles-daemon.enable = true;
            logind.settings.Login.IdleAction = lib.mkDefault "ignore";
          };

          workstation.power.dmsSettings = lib.mapAttrs (_: lib.mkDefault) {
            acMonitorTimeout = 0;
            acLockTimeout = 0;
            acSuspendTimeout = 0;
            acProfileName = "balanced";
            batteryMonitorTimeout = 900;
            batteryLockTimeout = 600;
            batterySuspendTimeout = 900;
            batteryProfileName = "power-saver";
            lockBeforeSuspend = true;
          };
        };
      };

    darwin.power-management =
      { config, lib, ... }:
      {
        power.sleep = {
          computer = "never";
          harddisk = "never";
          display = "never";
        };
        system.defaults.CustomSystemPreferences."com.apple.loginwindow".SleepDisabled = true;
        system.activationScripts = {
          power.text =
            let
              minutes = value: if value == "never" then "0" else toString value;
              sleep = minutes config.power.sleep.computer;
              disk = minutes config.power.sleep.harddisk;
              display = minutes config.power.sleep.display;
              timersOnly = config.power.sleep.allowSleepByPowerButton == null;
            in
            lib.mkMerge [
              (lib.mkIf timersOnly (
                lib.mkOrder 1400 ''
                  if ! /usr/bin/pmset -g custom | /usr/bin/awk '
                    /:$/ { profiles++ }
                    $1 == "sleep" && $2 == ${sleep} { computer++ }
                    $1 == "disksleep" && $2 == ${disk} { disk++ }
                    $1 == "displaysleep" && $2 == ${display} { display++ }
                    END { exit !(profiles && computer == profiles && disk == profiles && display == profiles) }
                  '; then
                ''
              ))
              (lib.mkOrder 1600 ''
                  /usr/bin/pmset -a sleep ${sleep} disksleep ${disk} displaysleep ${display}
                ${lib.optionalString timersOnly "fi"}
              '')
            ];
          postActivation.text = lib.mkAfter ''
            restart_power_failure=$(/usr/sbin/systemsetup -getrestartpowerfailure)
            if [[ "$restart_power_failure" != *"Not supported"* && "$restart_power_failure" != *": On" ]]; then
              /usr/sbin/systemsetup -setrestartpowerfailure on
            fi
            if ! /usr/bin/pmset -g | /usr/bin/grep -Eq '^[[:space:]]*SleepDisabled[[:space:]]+1$'; then
              /usr/bin/pmset -a disablesleep 1
            fi
          '';
        };
      };
  };
}
