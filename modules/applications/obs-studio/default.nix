{ inputs, config, ... }:
let
  inherit (config) features;
  recording = import ./_recording.nix;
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
      directory = "${home}/.config/obs-studio";
      files = recording { inherit pkgs home; };
    in
    {
      # The Linux frontend has no built-in application updater; Nix owns updates.
      programs.obs-studio.enable = true;
      systemd.tmpfiles.rules =
        map (path: "d ${path} :0700 :${user} :${group} - -") [
          "${home}/Videos"
          directory
          "${directory}/basic"
          "${directory}/basic/profiles"
          "${directory}/basic/profiles/Recording"
          "${directory}/basic/scenes"
        ]
        ++ lib.mapAttrsToList (path: file: "C ${directory}/${path} 0600 ${user} ${group} - ${file}") files;
    };
  flake.modules.darwin.obs-studio =
    { config, pkgs, ... }:
    let
      home = config.users.users.${config.system.primaryUser}.home;
      files = recording { inherit pkgs home; };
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
          prepare = pkgs.writeText "obs-studio.py" ''
            import json
            import subprocess
            from pathlib import Path

            def prepare(directory, replacement):
                """Seed editable OBS files once, resolving the Mac's display outside the Nix store."""
                writes = []
                for name, template in ${builtins.toJSON files}.items():
                    path = directory / name
                    if path.exists():
                        continue
                    contents = Path(template).read_text()
                    if path.suffix == ".json":
                        collection = json.loads(contents)
                        display = next(s for s in collection["sources"] if s["name"] == "Display Capture")
                        display["settings"]["display"] = int(subprocess.check_output([
                            "/usr/bin/osascript", "-l", "JavaScript", "-e",
                            'ObjC.import("CoreGraphics"); $.CGMainDisplayID()',
                        ]))
                        contents = json.dumps(collection, indent=2)
                    writes.append(replacement(path, contents))
                return writes
          '';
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
