{ inputs, ... }:
let
  release = builtins.fromJSON (builtins.readFile inputs.telegram-release);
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
