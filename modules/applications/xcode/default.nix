{ config, withSystem, ... }:
let
  inherit (config) features;
in
{
  flake.modules.darwin.xcode =
    { pkgs, lib, ... }:
    let
      unstable = withSystem pkgs.stdenv.hostPlatform.system ({ unstable, ... }: unstable);
      # Use the locked release metadata without requiring Apple's archive in the Nix store.
      releases = lib.filterAttrs (
        name: _: builtins.match "xcode_[0-9]+(_[0-9]+)*" name != null
      ) unstable.darwin;
      version = lib.last (
        lib.sort lib.versionOlder (lib.mapAttrsToList (_: package: package.version) releases)
      );
      setup = features.shell.darwinApplication {
        inherit pkgs;
        name = "setup-xcode";
        runtimeInputs = [ unstable.xcodes ];
        text = ''
          unset DEVELOPER_DIR SDKROOT TOOLCHAINS
          echo "Setting up Xcode ${version}..."
          xcodes install ${version} --directory /Applications --update --select --no-superuser
          if ! /usr/bin/xcodebuild -checkFirstLaunchStatus; then
            /usr/bin/sudo /usr/bin/xcodebuild -runFirstLaunch
          fi
          if ! /usr/bin/xcrun --sdk macosx metal --version >/dev/null 2>&1; then
            /usr/bin/xcodebuild -downloadComponent MetalToolchain
            /usr/bin/xcrun --sdk macosx metal --version
          fi
        '';
      };
    in
    {
      system.build.xcodeSetup = setup;
      environment.systemPackages = [
        unstable.xcodes
        setup
      ];
    };
}
