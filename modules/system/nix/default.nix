{ config, ... }:
let
  inherit (config) features;
in
{
  flake.modules = {
    generic.nix = {
      nixpkgs.config.allowUnfree = true;
      nix = {
        settings = {
          min-free = 10 * 1024 * 1024 * 1024;
          max-free = 20 * 1024 * 1024 * 1024;
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          substituters = [
            "https://cache.nixos.org"
            "https://devenv.cachix.org"
            "https://cache.numtide.com"
          ];
          trusted-public-keys = [
            "cache.nixos.org-1:6NCHdD59X431o0gWypbZGZpVJ8lrQ1kX7H7lYZ7cP0E="
            "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
            "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          ];
        };
        gc = {
          automatic = true;
          options = "--delete-older-than 7d";
        };
      };
    };
    nixos.nix =
      let
        shared = (config.features.modulesFor "generic").nix;
      in
      {
        config,
        lib,
        ...
      }:

      {
        imports = [ shared ];
        nix = {
          settings.trusted-users = lib.mkForce [ "root" ];
          optimise.automatic = true;
          gc.dates = "daily";
        };

        # Root's collector does not prune the user's XDG profile history.
        systemd.user = lib.mkIf config.nix.gc.automatic {
          services.nix-user-gc = {
            description = "Prune old Nix user profile generations and collect unused packages";
            unitConfig.ConditionUser = config.workstation.user;
            environment.XDG_STATE_HOME = "${config.users.users.${config.workstation.user}.home}/.local/state";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${config.nix.package}/bin/nix-collect-garbage ${config.nix.gc.options}";
            };
          };
          timers.nix-user-gc = {
            description = "Clean up Nix user profiles daily";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnCalendar = config.nix.gc.dates;
              Persistent = true;
            };
          };
        };

        assertions = [
          {
            assertion = config.nix.settings.trusted-users == [ "root" ];
            message = "Only root may be a trusted Nix user.";
          }
        ];
      };

    darwin.nix =
      let
        shared = (config.features.modulesFor "generic").nix;
      in
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        home = config.users.users.${config.workstation.user}.home;
        runtimes = features.shell.runtimes { inherit pkgs; };
        retention = config.workstation.nix.generationRetention;
        collectGarbage = "${runtimes.directory}/nix-collect-garbage ${config.nix.gc.options}";
        pruneProfile = profile: count: ''
          if [ -e ${lib.escapeShellArg profile} ]; then
            ${runtimes.directory}/nix-env --profile ${lib.escapeShellArg profile} --delete-generations ${count}
          fi
        '';
        gcCommand =
          name: pruning:
          lib.getExe (
            features.shell.application {
              inherit pkgs name;
              text = ''
                ${pruning}
                exec ${collectGarbage}
              '';
            }
          );
      in
      {
        imports = [ shared ];
        options.workstation.nix = {
          generationRetention = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  system = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "System generations to retain, including the current generation.";
                  };
                  active = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "Active application generations to retain, including the current generation.";
                  };
                };
              }
            );
            default = null;
            description = "Retain managed profiles by generation count instead of age, keeping only the current staged release.";
          };
          rollingProfiles = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            internal = true;
            description = "Managed rolling application profiles with a corresponding staged profile.";
          };
        };
        config = {
          nix.settings.trusted-users = [ "root" ];
          nix.gc = {
            options = lib.mkIf (retention != null) (lib.mkForce "");
            interval = {
              Hour = 3;
              Minute = 0;
            };
          };
          launchd = lib.mkIf config.nix.gc.automatic {
            daemons.nix-gc = {
              command = lib.mkForce (
                if retention == null then
                  collectGarbage
                else
                  gcCommand "nix-system-gc" (
                    pruneProfile "/nix/var/nix/profiles/system" "+${toString retention.system}"
                  )
              );
              # Also collect after boot/login when the daily interval was missed.
              serviceConfig.RunAtLoad = lib.mkForce true;
            };
            user.agents.nix-user-gc = {
              environment = {
                HOME = home;
                XDG_STATE_HOME = "${home}/.local/state";
              };
              command =
                if retention == null then
                  collectGarbage
                else
                  gcCommand "nix-user-gc" (
                    lib.concatMapStringsSep "\n" (
                      profile:
                      pruneProfile profile "+${toString retention.active}" + pruneProfile "${profile}-staged" "old"
                    ) config.workstation.nix.rollingProfiles
                  );
              serviceConfig = {
                RunAtLoad = true;
                StartCalendarInterval = config.nix.gc.interval;
                ProcessType = "Background";
                StandardOutPath = "${home}/.local/state/nix-darwin/nix-user-gc.log";
                StandardErrorPath = "${home}/.local/state/nix-darwin/nix-user-gc.log";
              };
            };
          };
        };
      };
  };
}
