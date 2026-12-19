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
      display = pkgs.writeShellApplication {
        name = "othinus-display";
        runtimeInputs = [
          config.programs.niri.package
          pkgs.brightnessctl
          pkgs.coreutils
          pkgs.systemd
          pkgs.zsh
        ];
        text = ''
          exec ${lib.getExe pkgs.zsh} -f ${./display.zsh} "$@"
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
          XF86MonBrightnessUp allow-when-locked=true allow-inhibiting=false repeat=false { spawn "${lib.getExe display}" "on"; }
          XF86MonBrightnessDown allow-when-locked=true allow-inhibiting=false repeat=false { spawn "${lib.getExe display}" "off"; }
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
            display-sleep = {
              description = "Put the panel back to sleep after unintended wakes";
              partOf = [ "graphical-session.target" ];
              after = [ "graphical-session.target" ];
              unitConfig.ConditionUser = user;
              serviceConfig = {
                ExecStart = "${lib.getExe display} watch";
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
                ExecStart = lib.getExe display;
              };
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
