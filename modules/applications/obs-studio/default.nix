{ inputs, config, ... }:
let
  inherit (config) features;
  recording =
    pkgs: home: hostName:
    let
      templates = import ./_recording.nix { inherit pkgs home hostName; };
    in
    pkgs.writeText "obs-studio.py" ''
      from functools import partial
      from runpy import run_path

      prepare = partial(run_path("${./settings.py}")["prepare"], ${builtins.toJSON templates})
    '';
in
{
  flake.modules.nixos.obs-studio =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = config.workstation.user;
      inherit (config.users.users.${user}) home group;
      settings = pkgs.writeText "obs-settings.json" (
        builtins.toJSON [
          {
            directory = ".config/obs-studio";
            process = "(obs|[.]obs-wrapped)";
            pgrep = "${pkgs.procps}/bin/pgrep";
            prepare = recording pkgs home config.networking.hostName;
          }
        ]
      );
    in
    {
      # The Linux frontend has no built-in application updater; Nix owns updates.
      programs.obs-studio.enable = true;
      systemd.tmpfiles.rules = [ "d ${home}/Videos :0700 :${user} :${group} - -" ];
      system.activationScripts.obsRecording = {
        deps = [ "users" ];
        text = ''
          ${pkgs.util-linux}/bin/runuser -u ${lib.escapeShellArg user} -- ${pkgs.python3}/bin/python3 \
            ${../../system/updates/app-settings.py} ${settings} apply
        '';
      };
    };
  flake.modules.darwin.obs-studio =
    { config, pkgs, ... }:
    let
      home = config.users.users.${config.system.primaryUser}.home;
    in
    {
      imports = [
        (features.updates.darwinAppSettings {
          process = "OBS";
          directory = "Library/Application Support/obs-studio";
          files."global.ini" = {
            format = "ini";
            settings.General.EnableAutoUpdates = false;
          };
          prepare = recording pkgs home config.networking.hostName;
        })
      ];
      environment.systemPackages = [
        (inputs.brew-nix.packages.${pkgs.stdenv.hostPlatform.system}.obs.overrideAttrs {
          # Preserve the vendor signature for Screen Recording permission.
          dontFixup = true;
        })
      ];
      system.defaults.CustomUserPreferences."com.obsproject.obs-studio" = {
        SUEnableAutomaticChecks = false;
        SUAutomaticallyUpdate = false;
      };
    };
}
