let
  common =
    { pkgs, ... }:
    let
      package = pkgs.callPackage ./_package.nix { };
      completion = pkgs.runCommand "linear-zsh-completion" { } ''
        ${package}/bin/linear completions zsh > "$out"
      '';
    in
    {
      environment.systemPackages = [ package ];
      programs.zsh.interactiveShellInit = ''
        source ${completion}
      '';
    };
in
{
  flake.modules.nixos.linear-cli = common;
  flake.modules.darwin.linear-cli = common;
}
