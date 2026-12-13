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
          fail() {
            echo "Failed: $1." >&2
            if [[ -n ''${NS_FAILURE_FILE-} ]]; then
              printf '%s\n' "$1" >"$NS_FAILURE_FILE"
            fi
            exit 1
          }
          metal_ready() {
            /usr/bin/xcrun --sdk macosx metal --version >/dev/null 2>&1
          }

          echo "Setting up Xcode ${version}..."
          # Keep sign-in and license prompts on the terminal outside the ns log.
          if ! { exec 3<>/dev/tty; } 2>/dev/null; then exec 3<>/dev/null; fi
          xcodes install ${version} --directory /Applications --update --select --no-superuser \
            <&3 >&3 2>&1 || fail 'installing or selecting Xcode ${version} (check sign-in in the terminal)'
          if ! /usr/bin/xcodebuild -license check >/dev/null 2>&1; then
            [[ -t 3 ]] || fail 'Xcode license review (run ns in a terminal)'
            /usr/bin/sudo /usr/bin/xcodebuild -license <&3 >&3 2>&1 || fail 'Xcode license review'
          fi
          exec 3>&-
          if ! /usr/bin/xcodebuild -checkFirstLaunchStatus; then
            /usr/bin/sudo /usr/bin/xcodebuild -runFirstLaunch || fail 'Xcode first launch'
          fi
          # The catalog request can fail while macOS finishes mounting Metal.
          for delay in 0 5 15; do
            if (( delay )); then
              echo "Waiting $delay seconds before checking Metal again..."
              sleep "$delay"
            fi
            if metal_ready; then exit 0; fi
            if /usr/bin/xcodebuild -downloadComponent MetalToolchain; then break; fi
          done
          /usr/bin/xcrun --sdk macosx metal --version || fail 'Metal toolchain setup'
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
