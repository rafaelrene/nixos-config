{ config, ... }:
let
  inherit (config) features;
  packages =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      runtimes = features.shell.runtimes { inherit pkgs; };
      githubAuth = features.nix.withGithubAuth { inherit pkgs; };
      notify = features.updates.notify { inherit pkgs; };
      home = config.users.users.${config.workstation.user}.home;
      state = "${home}/.local/state/nix-updates";
      darwin = pkgs.stdenv.hostPlatform.isDarwin;
      system = if darwin then "darwin" else "nixos";
      host = config.networking.hostName;
      configuration = "${system}Configurations.${host}";
      build = config.system.build;
      agents = lib.filterAttrs (_: package: package != null) {
        codex = build.codexUpdater or null;
        claude-code = build.claudeUpdater or null;
        antigravity-cli = build.antigravityUpdater or null;
      };
      releaseNames = lib.attrNames agents ++ lib.optional (build ? t3codeUpdater) "t3code";
      applicationSettings = pkgs.writeText "nix-application-updates.json" (
        builtins.toJSON {
          agents = map lib.getExe (lib.attrValues agents);
          xcode = if build ? xcodeSetup then lib.getExe build.xcodeSetup else null;
          unreal = if build ? unrealSetup then lib.getExe build.unrealSetup else null;
          releases = "${configuration}.config.system.build.updateReleases";
          t3 =
            if build ? t3codeUpdater then
              {
                stage = lib.getExe build.t3codeUpdater;
                activate = lib.getExe build.t3codeActivator;
              }
            else
              null;
        }
      );
      postSwitch = features.shell.application {
        inherit pkgs;
        name = "ns-post-switch";
        runtimeInputs = [ pkgs.jq ];
        text = ''
          # Older ns runs --activate jobs in the background without standard input.
          if [[ "''${1-}" == --activate ]]; then
            shift
            if { true </dev/tty; } 2>/dev/null; then exec </dev/tty; fi
          fi
          exec ${runtimes.zsh} -f ${./post-switch.zsh} ${./report.zsh} "''${1:-${applicationSettings}}"
        '';
      };
      updater = features.shell.application {
        inherit pkgs;
        name = "nix-update-packages";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          diffutils
          nix
          zsh
          jq
        ];
        text = ''
          exec ${lib.getExe githubAuth} ${runtimes.zsh} -f ${./report.zsh} \
            'Nix package updates' ${lib.escapeShellArg "${state}/packages.log"} ${lib.getExe notify} \
            ${./updates.zsh} ${lib.escapeShellArg config.workstation.checkout} ${./update-frontend-design.sh} ${applicationSettings} "$@"
        '';
      };
      rebuild = features.shell.application {
        inherit pkgs;
        name = "nix-switch-system";
        text =
          let
            output = if darwin then "system" else "config.system.build.toplevel";
            activate =
              if darwin then
                ''"$current/sw/bin/darwin-rebuild" activate''
              else
                ''"$current/sw/bin/nixos-rebuild" switch --no-reexec --store-path "$current"'';
          in
          ''
            # Only probe Nix's pure evaluation cache. A miss must leave evaluation and lock updates to rebuild.
            if current=$(NIX_ALLOW_EVAL=0 ${config.nix.package}/bin/nix path-info --offline --no-update-lock-file \
                --no-accept-flake-config "$1#${configuration}.${output}" 2>/dev/null) &&
              [[ "$current" -ef /run/current-system && "$current" -ef /nix/var/nix/profiles/system ]]; then
              echo "Reactivating the current system configuration..."
              exec ${activate}
            fi
            exec ${system}-rebuild switch --flake "$1#${host}"
          '';
      };
      settings = pkgs.writeText "nix-switch.zsh" (
        lib.toShellVars {
          inherit host;
          system_label = if darwin then "nix-darwin" else "NixOS";
          has_xcode = lib.boolToString (build ? xcodeSetup);
          has_unreal = lib.boolToString (build ? unrealSetup);
          checkout = config.workstation.checkout;
          rebuild = lib.getExe rebuild;
          github_auth = lib.getExe githubAuth;
          package_updater = lib.getExe updater;
          targets_file = "/etc/nix-update-targets.json";
          fallback_post_switch = lib.getExe postSwitch;
        }
      );
      switch = features.shell.application {
        inherit pkgs;
        name = "ns";
        runtimeInputs = with pkgs; [
          coreutils
          git
          nix
          zsh
          jq
        ];
        text = ''
          if [[ ''${NIX_UPDATE_NOTIFY:-true} == true ]] && { true </dev/tty; } 2>/dev/null; then
            ${runtimes.python3} ${./watch-password.py} "$$" ${lib.getExe notify} </dev/tty &
          fi
          exec ${runtimes.zsh} -f ${./report.zsh} --summary ${runtimes.python3} ${./progress.py} \
            'Nix system update' ${lib.escapeShellArg "${state}/ns.log"} ${lib.getExe notify} \
            ${./switch.zsh} ${settings} "$@"
        '';
      };
    in
    {
      system.build.ns = switch;
      system.build.updateReleases = pkgs.linkFarm "nix-update-releases" (lib.getAttrs releaseNames build);
      environment.etc."nix-update-targets.json".text = builtins.toJSON {
        postSwitch = lib.getExe postSwitch;
        # Already-installed versions of ns dispatch only the agents and T3 entries.
        agents = [ (lib.getExe postSwitch) ];
      };
      environment.systemPackages = [
        updater
        switch
      ];
    };
in
{
  flake.modules.nixos.updates = packages;
  flake.modules.darwin.updates = {
    imports = [ packages ];
    # Squirrel must inherit this at launch; restart running apps after changes.
    # Other Electron update checks/downloads may remain enabled.
    # Activation sets the current session; launchd does not retain it across logins.
    launchd.user.envVariables.DISABLE_UPDATE_CHECK = "1";
    environment.variables.DISABLE_UPDATE_CHECK = "1";
    launchd.user.agents.disable-squirrel-updates.serviceConfig = {
      ProgramArguments = [
        "/bin/launchctl"
        "setenv"
        "DISABLE_UPDATE_CHECK"
        "1"
      ];
      RunAtLoad = true;
    };
  };
}
