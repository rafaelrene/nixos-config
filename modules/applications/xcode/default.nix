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
          progress() {
            if [[ -n ''${NS_PROGRESS-} ]]; then
              printf '%s\t%s\n' "$1" "''${2-}" >>"$NS_PROGRESS" || true
            fi
          }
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
          if ! installed=$(xcodes installed ${version} --directory /Applications 2>/dev/null) ||
            [[ ! "$(/usr/bin/xcode-select -p 2>/dev/null)" -ef "$installed/Contents/Developer" ]]; then
            progress pause
            xcodes install ${version} --directory /Applications --update --select --no-superuser \
              <&3 >&3 2>&1 || fail 'installing or selecting Xcode ${version} (check sign-in in the terminal)'
          fi
          if ! /usr/bin/xcodebuild -license check >/dev/null 2>&1; then
            [[ -t 3 ]] || fail 'Xcode license review (run ns in a terminal)'
            progress pause
            /usr/bin/sudo /usr/bin/xcodebuild -license <&3 >&3 2>&1 || fail 'Xcode license review'
          fi
          exec 3>&-
          progress detail 'Checking first launch'
          if ! /usr/bin/xcodebuild -checkFirstLaunchStatus; then
            progress detail 'Running Xcode first launch'
            /usr/bin/sudo /usr/bin/xcodebuild -runFirstLaunch || fail 'Xcode first launch'
          fi
          # The catalog request can fail while macOS finishes mounting Metal.
          for delay in 0 5 15; do
            if (( delay )); then
              progress detail "Retrying Metal in ''${delay}s"
              echo "Waiting $delay seconds before checking Metal again..."
              sleep "$delay"
            fi
            progress detail 'Checking Metal'
            if metal_ready; then exit 0; fi
            progress detail 'Downloading Metal'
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
