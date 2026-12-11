{ config, ... }:
let
  modules = config.features.modulesFor "nixos";
in
{
  flake.modules.nixos.othinus.imports = [ modules.othinus-display ];
  flake.modules.nixos.othinus-display =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = config.workstation.user;
      displayResolution = config.workstation.niri.displayResolution;
      wakeDisplay = pkgs.writeShellApplication {
        name = "wake-display";
        runtimeInputs = [
          config.programs.niri.package
          pkgs.brightnessctl
          pkgs.coreutils
          pkgs.systemd
        ];
        text = ''
          for _attempt in {1..3}; do
            niri msg action power-on-monitors
            for _poll in {1..20}; do
              for dpms in /sys/class/drm/card*-eDP-1/dpms; do
                if [[ -r "$dpms" && "$(< "$dpms")" == On ]]; then
                  systemctl --user stop display-dimming.service
                  brightnessctl --class=backlight set 100%
                  exit 0
                fi
              done
              sleep 0.1
            done
            niri msg action power-off-monitors
          done
          echo "Internal display did not power on" >&2
          exit 1
        '';
      };
      batteryRefreshRate = pkgs.writeShellApplication {
        name = "niri-battery-refresh-rate";
        runtimeInputs = [
          config.programs.niri.package
          pkgs.coreutils
          pkgs.zsh
          pkgs.jq
          pkgs.systemd
          pkgs.upower
        ];
        text = ''
          exec ${lib.getExe pkgs.zsh} -f ${./battery-refresh-rate.zsh} "$@"
        '';
      };
    in
    {
      imports = [
        modules.niri
        modules.brightnessctl
      ];
      workstation.niri = {
        displayResolution = "2560x1440";
        extraConfig = ''
          output "eDP-1" {
              // The refresh service selects 165 Hz with VRR on AC and 60 Hz on battery.
              mode "${displayResolution}"
              scale 1.5
          }
        '';
        extraBinds = ''
          XF86MonBrightnessUp allow-when-locked=true repeat=false { spawn "${lib.getExe wakeDisplay}"; }
          XF86MonBrightnessDown allow-when-locked=true repeat=false { spawn-sh "systemctl --user start display-dimming.service && niri msg action power-off-monitors"; }
        '';
      };
      systemd = {
        user = {
          services = {
            niri-battery-refresh-rate = {
              description = "Adjust the internal display refresh rate to AC power";
              wantedBy = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              unitConfig.ConditionUser = user;
              serviceConfig = {
                ExecStart = "${lib.getExe batteryRefreshRate} ${displayResolution}";
                Restart = "always";
                RestartSec = 2;
              };
            };
            display-dimming = {
              description = "Blacken physical displays while preserving desktop capture";
              partOf = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              unitConfig.ConditionUser = user;
              serviceConfig = {
                # The panel's minimum backlight is still lit. A zero color ramp
                # makes scanout black without changing rendering or screenshots.
                ExecStartPre = "${pkgs.brightnessctl}/bin/brightnessctl --class=backlight --min-value=0 set 0";
                ExecStart = "${lib.getExe pkgs.wl-gammactl} -b 0";
                Restart = "on-failure";
                RestartSec = 2;
              };
            };
            display-brightness-schedule = {
              description = "Apply the daytime or nighttime display brightness";
              wantedBy = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              unitConfig.ConditionUser = user;
              serviceConfig = {
                Type = "oneshot";
                Restart = "on-failure";
                RestartSec = 5;
                # The timer runs before login too; display commands need a session.
                ExecCondition = "${pkgs.systemd}/bin/systemctl --user is-active --quiet graphical-session.target";
              };
              # Check local time so login and missed runs apply the current schedule.
              script = ''
                case "$(${pkgs.coreutils}/bin/date +%H)" in
                  2[1-3]|0[0-9])
                    ${pkgs.systemd}/bin/systemctl --user start display-dimming.service
                    ${lib.getExe config.programs.niri.package} msg action power-off-monitors
                    ;;
                  *)
                    ${lib.getExe wakeDisplay}
                    ;;
                esac
              '';
            };
          };
          timers.display-brightness-schedule = {
            wantedBy = [ "timers.target" ];
            unitConfig.ConditionUser = user;
            timerConfig = {
              OnCalendar = "*-*-* 10,21:00:00";
              AccuracySec = "1s";
              Persistent = true;
            };
          };
        };
      };
      # WantedBy does not start a new timer under an already active target.
      # NixOS runs user activation on boot and every switch, including ns/nups.
      system.userActivationScripts.display-brightness-schedule = ''
        if [ "$(${pkgs.coreutils}/bin/id -un)" = ${lib.escapeShellArg user} ]; then
          ${pkgs.systemd}/bin/systemctl --user restart display-brightness-schedule.timer
          if ${pkgs.systemd}/bin/systemctl --user is-active --quiet graphical-session.target; then
            ${pkgs.systemd}/bin/systemctl --user restart display-brightness-schedule.service
          fi
        fi
      '';
    };
}
