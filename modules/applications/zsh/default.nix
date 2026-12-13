{ config, ... }:
let
  inherit (config) features;
  common =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      runtimes = features.shell.runtimes { inherit pkgs; };
    in
    {
      programs.zsh = {
        enable = true;
        enableCompletion = true;
        enableGlobalCompInit = false;
        histFile = "$HOME/.local/state/zsh/history";
        interactiveShellInit = lib.mkOrder 900 ''
          ${lib.optionalString config.programs.zsh.enableCompletion "source ${./completion.zsh} ${pkgs.coreutils}/bin/sha256sum"}
          source ${./config.zsh}
        '';
        # Global Nix configuration replaces zsh's first-run setup wizard.
        shellInit = ''
          zsh-newuser-install() { :; }
        '';
      };
      users.users.${config.workstation.user}.shell =
        if pkgs.stdenv.hostPlatform.isDarwin then runtimes.zsh else pkgs.zsh;
      environment.shellAliases = {
        ls = "eza -la --icons=auto --group-directories-first";
        vim = "nvim";
        v = "nvim";
        pn = "pnpm";
      };
    };
in
{
  flake.modules.nixos.zsh = {
    imports = [ common ];
  };
  flake.modules.darwin.zsh =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      runtimes = features.shell.runtimes { inherit pkgs; };
    in
    {
      imports = [ common ];
      environment = {
        shells = [ runtimes.zsh ];
        systemPath = lib.mkBefore [
          "$HOME/.local/bin"
        ];
        variables = {
          SHELL = runtimes.zsh;
          LANG = "en_US.UTF-8";
          LC_ALL = "en_US.UTF-8";
        };
      };
      programs.zsh = {
        interactiveShellInit = lib.mkBefore ''
          # Darwin only installs environment aliases in login shells by default.
          ${config.system.build.setAliases.text}
        '';
      };
      # Only shell settings are managed for the existing macOS administrator.
      system.activationScripts.postActivation.text =
        lib.mkIf (!(builtins.elem config.workstation.user config.users.knownUsers))
          ''
            if [[ "$(/usr/bin/dscl . -read ${lib.escapeShellArg "/Users/${config.workstation.user}"} UserShell 2>/dev/null || true)" != "UserShell: "${lib.escapeShellArg runtimes.zsh} ]]; then
              /usr/bin/dscl . -create ${lib.escapeShellArg "/Users/${config.workstation.user}"} UserShell ${lib.escapeShellArg runtimes.zsh}
            fi
          '';
    };
}
