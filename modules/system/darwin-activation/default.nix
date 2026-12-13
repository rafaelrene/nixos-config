{ inputs, config, ... }:
let
  inherit (config) features;
in
{
  flake.modules.darwin.system =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      runtimes = features.shell.runtimes { inherit pkgs; };
      tools = pkgs.callPackage "${inputs.nix-darwin}/pkgs/nix-tools" {
        stdenv = pkgs.stdenv // {
          shell = runtimes.bash;
        };
        inherit (config.system) profile;
        inherit (config.environment) systemPath;
        nixPath = lib.optionalString config.nix.enable (lib.concatStringsSep ":" config.nix.nixPath);
        nixPackage = if config.nix.enable then config.nix.package else null;
      };
      rebuild = tools.darwin-rebuild.overrideAttrs (previous: {
        dontPatchShebangs = true;
        postInstall = previous.postInstall + ''
          ${pkgs.bash}/bin/bash -n "$out/bin/darwin-rebuild"
        '';
      });
      user = lib.escapeShellArg config.system.primaryUser;
      asUser = ''launchctl asuser "$(id -u -- ${user})" sudo --user=${user} --'';
      defaults = config.system.activationScripts.userDefaults.text;
      # Keep the upstream domain mappings and shell quoting, including multiline plists.
      batchedDefaults =
        let
          commands =
            lib.replaceStrings
              [
                "${asUser} defaults write "
                ''echo >&2 "restarting Dock..."''
                "killall -qu ${user} Dock || true"
              ]
              [
                ''printf '%s\0' ''
                ""
                ""
              ]
              defaults;
        in
        if defaults == "" || lib.hasInfix "defaults write " commands then
          defaults
        else
          ''
            (
              ${commands}
            ) | ${asUser} ${runtimes.python3} ${./apply-defaults.py} ${user}
          '';
      buildUsers = lib.genAttrs config.users.knownUsers (
        name:
        if config.users.users ? ${name} then
          let
            account = config.users.users.${name};
          in
          [
            account.uid
            account.gid
            account.description
          ]
        else
          null
      );
      onlyBuildUsers =
        config.users.knownUsers != [ ]
        && lib.all (
          name:
          builtins.match "_?nixbld[0-9]+" name != null
          && (
            !(config.users.users ? ${name})
            || (config.users.users.${name}.shell == null && config.users.users.${name}.name == name)
          )
        ) config.users.knownUsers;
      userManifest = pkgs.writeText "nix-build-users.json" (builtins.toJSON buildUsers);
      activation =
        let
          withDefaults =
            if defaults == "" then
              config.system.activationScripts.script.text
            else
              lib.replaceStrings [ defaults ] [ batchedDefaults ] config.system.activationScripts.script.text;
          # Permission failures must preserve existing macOS privacy approvals.
          filtered = lib.concatStringsSep "\n" (
            lib.filter (
              line:
              builtins.match "[[:space:]]*(/usr/bin/)?tccutil reset .*" line == null
              && !(lib.hasInfix "# and we can reset it to ensure the user gets another prompt" line)
            ) (lib.splitString "\n" withDefaults)
          );
          # Retain nix-darwin's copy flags and stale-app pruning for every cache miss.
          appCopy = ''/bin/rsync "''${rsyncFlags[@]}"'';
          script =
            lib.replaceStrings
              [
                appCopy
                "launchctl unload '/Library/LaunchDaemons/"
                "launchctl load -w '/Library/LaunchDaemons/"
                ''launchctl unload "/Library/LaunchDaemons/''
              ]
              [
                ''${appCopy} "''${app_excludes[@]}"''
                "system_launchctl unload '/Library/LaunchDaemons/"
                "system_launchctl load -w '/Library/LaunchDaemons/"
                ''system_launchctl unload "/Library/LaunchDaemons/''
              ]
              filtered;
        in
        assert lib.assertMsg (lib.hasInfix appCopy filtered) "nix-darwin application copy flags changed.";
        assert lib.assertMsg (
          !lib.hasInfix "tccutil reset " script
        ) "Darwin activation must not reset existing macOS privacy approvals.";
        script;
      activationShebang = "#!/usr/bin/env -i ${pkgs.stdenv.shell}\n";
    in
    {
      environment.systemPackages = [ rebuild ];
      system = {
        activationScripts = {
          users.text = lib.mkIf onlyBuildUsers (
            lib.mkMerge [
              (lib.mkOrder 400 ''
                if ! /usr/bin/python3 ${./check-build-users.py} ${userManifest}; then
              '')
              (lib.mkOrder 1600 "fi")
            ]
          );
          time.text = lib.mkIf (config.time.timeZone != null) (
            lib.mkMerge [
              (lib.mkBefore ''
                if [[ $(readlink /etc/localtime || true) != */zoneinfo/${lib.escapeShellArg config.time.timeZone} ]]; then
              '')
              (lib.mkAfter "fi")
            ]
          );
          networking.text = lib.mkMerge [
            (lib.mkBefore ''
              scutil() {
                if [[ $1 == --set && $(/usr/sbin/scutil --get "$2" 2>/dev/null || true) == "$3" ]]; then
                  return 0
                fi
                /usr/sbin/scutil "$@"
              }
            '')
            (lib.mkAfter "unset -f scutil")
          ];
        };
        tools.darwin-rebuild.enable = false;
        build.darwin-rebuild = lib.mkForce rebuild;
        # Apple's shell bootstraps the first installation, then hands activation
        # to the same locally signed Nix Bash used for every subsequent switch.
        systemBuilderArgs.activationScript =
          assert lib.hasPrefix activationShebang activation;
          ''
            #!/usr/bin/env -i /bin/bash
            # shellcheck shell=bash disable=SC2096
            if [ "$(/usr/bin/id -u)" -ne 0 ]; then
              printf >&2 'activate must be run as root\n'
              exit 2
            fi
            if [ "$BASH" != ${lib.escapeShellArg runtimes.bash} ]; then
              /usr/bin/python3 ${../darwin-identity/install.py} ${config.system.build.darwinIdentityManifest} bootstrap || exit $?
              exec ${runtimes.bash} "$0" "$@"
            fi
            if [ "''${1-}" = --launchd-activation ]; then
              shift
            elif [ "''${checkActivation:-0}" != 1 ]; then
              exec ${runtimes.bash} ${./launchd-activation.sh} \
                ${lib.escapeShellArg config.workstation.user} ${runtimes.bash} "$0" --launchd-activation "$@"
            fi
          ''
          + builtins.readFile ./launchd-commands.sh
          + lib.removePrefix activationShebang activation;
        systemBuilderCommands = ''
          ${pkgs.bash}/bin/bash -n "$out/activate"
        '';
      };
    };
}
