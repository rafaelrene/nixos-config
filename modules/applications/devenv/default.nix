{ inputs, ... }:
let
  common =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      home = config.users.users.${config.workstation.user}.home;
      trustedRoots = [
        "${home}/.local/share/t3code/worktrees"
      ]
      ++ lib.optional (config.workstation.worktreesRoot != null) config.workstation.worktreesRoot
      # Proserpina's XDG T3 directory aliases existing ~/.t3 state.
      ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin "${home}/.t3/worktrees";
      trustHook = pkgs.writeText "devenv-t3-trust.zsh" (
        lib.replaceStrings
          [ "@trusted-roots@" ]
          [ (lib.concatMapStringsSep " " lib.escapeShellArg trustedRoots) ]
          (builtins.readFile ./trust-t3.zsh)
      );
      hook = pkgs.runCommand "devenv-hooks" { } ''
        mkdir -p "$out"
        ${lib.getExe pkgs.devenv} hook zsh > "$out/default.zsh"
        ${lib.getExe pkgs.devenv} hook zsh -- --no-tui --no-reload > "$out/t3.zsh"
      '';
    in
    {
      environment.systemPackages = [ pkgs.devenv ];
      programs.zsh.interactiveShellInit = lib.mkAfter ''
        # T3 queues project scripts before the first prompt. Devenv's terminal
        # UI and reload session can consume that input during activation.
        if [[ -n "''${T3CODE_PROJECT_ROOT:-}" ]]; then
          source ${hook}/t3.zsh
        else
          source ${hook}/default.zsh
        fi
        source ${trustHook}

        # Activate before T3's queued setup commands, using the native hook so
        # leaving the project deactivates it. Stop startup if activation fails.
        if [[ -n "''${T3CODE_PROJECT_ROOT:-}" && -z "''${DEVENV_ROOT:-}" ]]; then
          () {
            local original_devenv=''${functions[devenv]-}
            # The native hook ignores failures; queued setup must not continue.
            devenv() { command devenv "$@" || exit $?; }
            _devenv_trust_t3
            _devenv_hook
            [[ "$_DEVENV_HOOK_UNTRUSTED" != "$PWD" ]] || exit 2
            if [[ -n "$original_devenv" ]]; then
              functions[devenv]=$original_devenv
            else
              unfunction devenv
            fi
          }
        fi
      '';
      # Keep upstream's dependency pins so its binary cache matches on both hosts.
      nixpkgs.overlays = [ inputs.devenv.overlays.default ];
    };
in
{
  flake.modules.nixos.devenv =
    { config, ... }:
    let
      user = config.workstation.user;
      home = config.users.users.${user}.home;
      group = config.users.users.${user}.group;
    in
    {
      imports = [ common ];
      systemd.tmpfiles.rules = [
        "d ${home}/.config/devenv 0755 ${user} ${group} - -"
        "L+ ${home}/.config/devenv/config.yaml - - - - ${./config.yaml}"
      ];
    };
  flake.modules.darwin.devenv = {
    imports = [ common ];
    workstation.links.".config/devenv/config.yaml" = "${./config.yaml}";
  };
}
