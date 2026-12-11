{ config, inputs, ... }:
let
  inherit (config) features;
  server =
    { pkgs, hostname }:
    pkgs.writeShellApplication {
      name = "run-rex-server";
      text = ''
        rex_hostname=${pkgs.lib.escapeShellArg "rex-${pkgs.lib.toLower hostname}"}
        ${builtins.readFile ./server.sh}
      '';
    };
in
{
  flake.modules = {
    generic.rex =
      { config, lib, ... }:
      {
        environment.etc."rex/init.lua".text =
          lib.concatMapStrings
            (host: ''
              rex.host {
                label = "${host}",
                endpoint = "https://rex-${host}.ocelot-edmontosaurus.ts.net",
              }
            '')
            (
              lib.remove (lib.toLower config.networking.hostName) [
                "othinus"
                "proserpina"
                "nephtys"
              ]
            );
      };
    nixos.rex =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        user = config.workstation.user;
        package = inputs.rex-linux.packages.${pkgs.stdenv.hostPlatform.system}.rex;
        run = server {
          inherit pkgs;
          hostname = config.networking.hostName;
        };
      in
      {
        imports = [ (features.modulesFor "generic").rex ];
        environment.systemPackages = [ package ];
        users.users.${user}.linger = true;
        systemd.user.services.rex = {
          description = "Personal Rex server";
          wantedBy = [ "default.target" ];
          unitConfig.ConditionUser = user;
          environment = {
            PATH = lib.mkForce "/run/current-system/sw/bin";
            SHELL = lib.getExe pkgs.zsh;
          };
          serviceConfig = {
            ExecStart = lib.getExe run;
            Restart = "always";
            RestartSec = 5;
            KillMode = "mixed";
            UMask = "0077";
          };
        };
      };
    darwin.rex =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        user = config.workstation.user;
        home = config.users.users.${user}.home;
        runtimes = features.shell.runtimes { inherit pkgs; };
        package = features.rex.package { inherit pkgs; };
        run = server {
          inherit pkgs;
          hostname = config.networking.hostName;
        };
        terminal = features.shell.darwinApplication {
          inherit pkgs;
          name = "rex-terminal";
          text = ''
            if (( $# )); then
              ${lib.getExe package} new --cwd "$1" >/dev/null
            fi
            exec /usr/bin/open -a '/Applications/Nix Apps/Rex Beta.app'
          '';
        };
      in
      {
        imports = [
          (features.modulesFor "generic").rex
          (features.modulesFor "darwin").user-files
        ];
        options.workstation.rex.defaultTerminal = lib.mkEnableOption "Rex as the workstation terminal";
        config = {
          environment.systemPackages = [ package ];
          workstation.stateAliases.".local/state/rex" = "Library/Application Support/rex";
          environment.variables.TERMINAL = lib.mkIf config.workstation.rex.defaultTerminal (
            lib.getExe terminal
          );
          # Rex forces update checks; updates require an explicit install choice.
          system.defaults.CustomUserPreferences."com.superlogical.rex" = {
            SUAutomaticallyUpdate = false;
            "rex.server.tailnet-enabled" = true;
            "rex.server.tailnet-outbound" = true;
            "rex.server.tailnet-allow-tailnet-members" = false;
            "rex.server.tailnet-hostname" = "rex-${lib.toLower config.networking.hostName}";
          };
          launchd.daemons.rex = {
            command = lib.getExe run;
            environment = {
              HOME = home;
              PATH = "${runtimes.directory}:/nix/var/nix/profiles/system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin";
              SHELL = runtimes.zsh;
              NIX_SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
            };
            serviceConfig = {
              UserName = user;
              WorkingDirectory = home;
              RunAtLoad = true;
              KeepAlive = true;
              ThrottleInterval = 5;
              Umask = 63;
              StandardOutPath = "${home}/Library/Logs/rex-server.log";
              StandardErrorPath = "${home}/Library/Logs/rex-server.log";
            };
          };
        };
      };
  };
}
