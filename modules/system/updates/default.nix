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
      system = if pkgs.stdenv.hostPlatform.isDarwin then "darwin" else "nixos";
      build = config.system.build;
      agents = lib.filterAttrs (_: package: package != null) {
        codex = build.codexUpdater or null;
        claude-code = build.claudeUpdater or null;
        antigravity-cli = build.antigravityUpdater or null;
      };
      releaseNames = lib.attrNames agents ++ lib.optional (build ? t3codeUpdater) "t3code";
      stageSettings = pkgs.writeText "nix-update-targets.json" (
        builtins.toJSON {
          agents = map lib.getExe (lib.attrValues agents);
          releases = "${system}Configurations.${config.networking.hostName}.config.system.build.updateReleases";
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
      updater = features.shell.application {
        inherit pkgs;
        name = "nix-update-packages";
        runtimeInputs = with pkgs; [
          coreutils
          curl
          nix
          zsh
          jq
        ];
        text = ''
          exec ${lib.getExe githubAuth} ${runtimes.zsh} -f ${./report.zsh} \
            'Nix package updates' ${lib.escapeShellArg "${state}/packages.log"} ${lib.getExe notify} \
            ${./updates.zsh} ${lib.escapeShellArg config.workstation.checkout} ${./update-frontend-design.sh} ${stageSettings} "$@"
        '';
      };
      settings = pkgs.writeText "nix-switch.zsh" (
        lib.toShellVars {
          checkout = config.workstation.checkout;
          hostname = config.networking.hostName;
          rebuild = if pkgs.stdenv.hostPlatform.isDarwin then "darwin-rebuild" else "nixos-rebuild";
          github_auth = lib.getExe githubAuth;
          package_updater = lib.getExe updater;
          targets_file = "/etc/nix-update-targets.json";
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
          exec ${runtimes.zsh} -f ${./report.zsh} \
            'Nix system update' ${lib.escapeShellArg "${state}/ns.log"} ${lib.getExe notify} \
            ${./switch.zsh} ${settings} "$@"
        '';
      };
    in
    {
      system.build.ns = switch;
      system.build.updateReleases = pkgs.linkFarm "nix-update-releases" (lib.getAttrs releaseNames build);
      environment.etc."nix-update-targets.json".source = stageSettings;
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
