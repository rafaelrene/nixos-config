{ inputs, lib, ... }:
let
  release = lib.findFirst (cask: cask.token == "telegram") (throw "Telegram is missing") (
    builtins.fromJSON (builtins.readFile (inputs.current-casks + "/cask.json"))
  );
in
{
  # Native updater disablement has not been verified for this application.
  flake.modules.darwin.telegram = { pkgs, ... }: {
    environment.systemPackages = [
      (inputs.brew-nix.packages.${pkgs.stdenv.hostPlatform.system}.telegram.overrideAttrs {
        inherit (release) version;
        src = pkgs.fetchurl {
          inherit (release) url sha256;
        };
        dontFixup = true;
        doInstallCheck = true;
        installCheckPhase = ''
          /usr/bin/codesign --verify --deep --strict "$out/Applications/Telegram.app"
        '';
      })
    ];
  };
}
