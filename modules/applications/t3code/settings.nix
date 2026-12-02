{ config, lib, ... }:
let
  inherit (config) features;
in
{
  options.features.t3code.settings = lib.mkOption {
    type = lib.types.functionTo (lib.types.attrsOf lib.types.raw);
    description = "Generate shared T3 Code native settings and their merge expressions.";
  };

  config.features.t3code.settings =
    {
      lib,
      pkgs,
      home,
    }:
    let
      agentProfile = "${home}/.local/state/nix/profiles/llm-agents";
      executableSuffix = lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "-executables";
      themes = features.t3code.themes { inherit lib pkgs; };
      plainThemeJSON = builtins.toJSON themes.plain;
      yorhaThemeJSON = builtins.toJSON themes.yorha;
      nierThemeFiles = lib.concatMapAttrs (
        name: type:
        lib.optionalAttrs (type == "regular" && lib.hasSuffix ".json" name) {
          "${name}" = ./nier-themes + "/${name}";
          "${lib.removeSuffix ".json" name}.jpg" = ../../../wallpapers/nier-automata-dark-6o5qjl.jpg;
        }
      ) (builtins.readDir ./nier-themes);
      desktop = pkgs.writeText "t3code-desktop-settings.json" (
        builtins.toJSON {
          # Both native clients connect to the separately managed server.
          localEnvironmentEnabled = false;
        }
      );
      client = pkgs.writeText "t3code-client-settings.json" (
        builtins.toJSON {
          notificationMode = "notifications-and-sound";
        }
      );
      server = pkgs.writeText "t3code-declared-settings.json" (
        builtins.toJSON {
          continueThreadsAfterServerUpdate = true;
          defaultTheme = themes.yorha.id;
          # Reapply the selection when the palette changes, not every restart.
          defaultThemeSetAt = builtins.hashString "sha256" yorhaThemeJSON;
          providerInstances = {
            codex = {
              driver = "codex";
              enabled = true;
              config = {
                binaryPath = "${agentProfile}-codex${executableSuffix}/bin/codex";
                homePath = "${home}/.local/share/codex";
              };
            };
            claudeAgent = {
              driver = "claudeAgent";
              enabled = true;
              config = {
                binaryPath = "${agentProfile}-claude-code${executableSuffix}/bin/claude";
                homePath = "${home}/.local/share/claude";
              };
            };
            antigravity = {
              driver = "antigravity";
              enabled = true;
              config.binaryPath = "${agentProfile}-antigravity-cli${executableSuffix}/bin/agy";
            };
          };
        }
      );
    in
    {
      inherit
        server
        desktop
        client
        ;
      themeFiles = {
        "${themes.plain.id}.json" = pkgs.writeText "t3code-workstation-theme.json" plainThemeJSON;
        "${themes.yorha.id}.json" = pkgs.writeText "t3code-yorha-theme.json" yorhaThemeJSON;
        "${themes.yorha.id}.jpg" = ../../../wallpapers/nier-automata-yorha-285v3m.jpg;
      }
      // nierThemeFiles;
      merge = ''. *= load("${server}") | del(.providerInstances["codex", "claudeAgent", "antigravity"].config.enabled)'';
      desktopMerge = ". *= load(\"${desktop}\")";
    };
}
