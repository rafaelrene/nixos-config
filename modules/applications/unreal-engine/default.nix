{ config, withSystem, ... }:
let
  inherit (config) features;
in
{
  flake.modules.darwin.unreal-engine =
    { config, pkgs, ... }:
    let
      # Legendary 0.21.1 supports symlinks in Epic's Mac bundles.
      legendary = withSystem pkgs.stdenv.hostPlatform.system ({ unstable, ... }: unstable.legendary-gl);
      root = "/Users/Shared/Epic Games/UE_5.9";
      setup = features.shell.darwinApplication {
        inherit pkgs;
        name = "setup-unreal-engine";
        runtimeInputs = [
          legendary
          pkgs.jq
        ];
        runtimeEnv = {
          UE_ROOT = root;
          DESKTOP_SESSION_SERVICE = config.launchd.user.agents.desktop-session.serviceConfig.Label;
        };
        text = builtins.readFile ./setup.sh;
      };
    in
    {
      imports = [
        (features.modulesFor "darwin").desktop-session
        (features.updates.darwinAppSettings {
          process = "legendary";
          directory = ".config/legendary";
          files."config.ini" = {
            format = "ini";
            settings.Legendary = {
              disable_update_check = true;
              disable_update_notice = true;
              install_platform_fallback = false;
            };
          };
        })
      ];
      system.build.unrealSetup = setup;
      environment.variables.UE_ROOT = root;
      workstation.desktop.defaultApplications = ''
        com.epicgames.UnrealEditor .uproject all ${root}/Engine/Binaries/Mac/UnrealEditor.app
      '';
      # UE 5.9's file interception loses generated headers and can crash libUbaHost on macOS.
      workstation.links.".unrealrc" = toString (
        pkgs.writeText "unrealrc" ''
          export UnrealBuildTool_UnrealBuildAccelerator__AllowDetour=false
        ''
      );
      environment.systemPackages = [
        legendary
        setup
      ];
    };
}
