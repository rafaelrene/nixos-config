{ config, ... }:
let
  inherit (config) features;
  common =
    { lib, pkgs, ... }:
    let
      executable =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "${(features.shell.runtimes { inherit pkgs; }).directory}/zoxide"
        else
          lib.getExe pkgs.zoxide;
      initialization = pkgs.runCommand "zoxide-zsh-init" { } ''
        ${lib.getExe pkgs.zoxide} init zsh --cmd cd > "$out"
      '';
    in
    {
      environment.systemPackages = [ pkgs.zoxide ];
      programs.zsh.interactiveShellInit = ''
        if [[ -v _ZO_ECHO || -v _ZO_RESOLVE_SYMLINKS ]]; then
          eval "$(${executable} init zsh --cmd cd)"
        else
          source ${initialization}
        fi
      '';
    };
in
{
  flake.modules = {
    nixos.zoxide = common;
    darwin.zoxide = common;
  };
}
