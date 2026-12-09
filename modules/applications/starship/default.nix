{ config, ... }:
let
  inherit (config) features;
  configuration =
    { lib, pkgs, ... }:
    let
      theme = features.theme { inherit lib pkgs; };
      settings = builtins.fromTOML (builtins.readFile ./starship.toml);
      starshipConfig = (pkgs.formats.toml { }).generate "starship.toml" (
        settings
        // {
          palette = "workstation";
          palettes.workstation = builtins.mapAttrs (_: color: "#${color}") theme.colors;
        }
      );
    in
    starshipConfig;
  common =
    { lib, pkgs, ... }:
    let
      theme = features.theme { inherit lib pkgs; };
      executable =
        if pkgs.stdenv.hostPlatform.isDarwin then
          "${(features.shell.runtimes { inherit pkgs; }).directory}/starship"
        else
          lib.getExe pkgs.starship;
      initialization = pkgs.runCommand "starship-zsh-init" { } ''
        ${lib.getExe pkgs.starship} init zsh --print-full-init > "$out"
        substituteInPlace "$out" --replace-fail '${lib.getExe pkgs.starship}' '${executable}'
      '';
    in
    {
      environment.systemPackages = [ pkgs.starship ];
      environment.variables.STARSHIP_CONFIG = "$HOME/.config/starship/starship.toml";
      programs.zsh.promptInit = ''
        source ${initialization}
        RPROMPT='%B%F{#${theme.colors.yellow}} at %*%f%b'
      '';
    };
in
{
  flake.modules.nixos.starship =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = config.workstation.user;
      home = config.users.users.${user}.home;
      group = config.users.users.${user}.group;
      starshipConfig = configuration { inherit lib pkgs; };
    in
    {
      imports = [ common ];
      systemd.tmpfiles.rules = [
        "d ${home}/.config/starship 0700 ${user} ${group} - -"
        "L+ ${home}/.config/starship/starship.toml - - - - ${starshipConfig}"
      ];
    };
  flake.modules.darwin.starship =
    {
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ common ];
      workstation.links.".config/starship/starship.toml" = toString (configuration {
        inherit lib pkgs;
      });
    };
}
