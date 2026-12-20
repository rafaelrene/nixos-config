{ inputs, ... }:
{
  flake.modules.nixos.ardia = { pkgs, ... }: {
    # Ardia can still announce releases, but only Nix can install them.
    environment.systemPackages = [
      inputs.ardia-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
  flake.modules.darwin.ardia = { pkgs, ... }: {
    environment.systemPackages = [
      (inputs.brew-nix.packages.${pkgs.stdenv.hostPlatform.system}.ardia.overrideAttrs {
        dontFixup = true;
      })
    ];
    system.defaults.CustomUserPreferences."com.ardia.browser" = {
      SUEnableAutomaticChecks = false;
      SUAutomaticallyUpdate = false;
    };
  };
}
