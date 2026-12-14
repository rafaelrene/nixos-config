{
  config,
  inputs,
  lib,
  ...
}:
let
  inherit (config) features;
  hostIds = {
    othinus = "b20ed557-ed19-5d12-ac0d-4f6f55131162";
    proserpina = "8069c177-7314-5890-b41a-15adc6c1442f";
    nephtys = "631721d6-8442-5e9e-a559-1312ea7b433c";
  };
  peersFor = hostname: lib.remove (lib.toLower hostname) (builtins.attrNames hostIds);
  endpointFor = host: "https://rex-${host}.ocelot-edmontosaurus.ts.net";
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
        environment.etc."rex/init.lua".text = lib.concatMapStrings (host: ''
          rex.host {
            id = "host:${hostIds.${host}}",
            label = "${host}",
            endpoint = "${endpointFor host}",
          }
        '') (peersFor config.networking.hostName);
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
        guiHosts = pkgs.writeText "rex-gui-hosts.json" (
          builtins.toJSON {
            formatVersion = 1;
            records = map (host: {
              id = lib.toUpper hostIds.${host};
              name = host;
              icon = "server";
              preferredURL = endpointFor host;
              locators = [ (endpointFor host) ];
              acceptsAnonymousClients = false;
            }) (peersFor config.networking.hostName);
          }
        );
        configureGuiHosts = pkgs.writeShellApplication {
          name = "configure-rex-gui-hosts";
          text = ''
            exec /usr/bin/python3 ${./gui-hosts.py} ${guiHosts} ${lib.getExe package}
          '';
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
          services.skhd.skhdConfig = lib.mkIf config.services.skhd.enable ''
            alt - return : ${lib.getExe terminal}
          '';
          environment.variables.TERMINAL = lib.mkIf config.workstation.rex.defaultTerminal (
            lib.getExe terminal
          );
          system = {
            # Rex forces update checks; updates require an explicit install choice.
            defaults.CustomUserPreferences."com.superlogical.rex" = {
              SUAutomaticallyUpdate = false;
              "rex.server.tailnet-enabled" = true;
              "rex.server.tailnet-outbound" = true;
              "rex.server.tailnet-allow-tailnet-members" = false;
              "rex.server.tailnet-hostname" = "rex-${lib.toLower config.networking.hostName}";
            };
            build.rexGuiHosts = configureGuiHosts;
            activationScripts.postActivation.text = lib.mkAfter ''
              /bin/launchctl asuser "$(/usr/bin/id -u ${lib.escapeShellArg user})" \
                /usr/bin/sudo -H -u ${lib.escapeShellArg user} -- ${lib.getExe configureGuiHosts}
            '';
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
