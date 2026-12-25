{ lib, ... }:
let
  applySettings =
    {
      home,
      lib,
      pkgs,
    }:
    let
      directory = "${home}/.gemini/antigravity-cli";
      settings = "${directory}/settings.json";
    in
    ''
      set -eu
      umask 077
      ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg directory}
      if ! test -e ${lib.escapeShellArg settings}; then
        printf '{}\n' > ${lib.escapeShellArg settings}
      fi
      # Keep all prompt history entries on disk indefinitely (default trims to 2000 on exit).
      ${pkgs.yq-go}/bin/yq --inplace --output-format=json '.historySize = -1' ${lib.escapeShellArg settings}
    '';
in
{
  flake.modules = lib.genAttrs [ "nixos" "darwin" ] (platform: {
    antigravity =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        user = config.workstation.user;
        inherit (config.users.users.${user}) home;
        # Merge in place rather than symlinking: Antigravity CLI rewrites settings.json
        # atomically and stores machine-local keys such as trustedWorkspaces.
        script = pkgs.writeShellScript "antigravity-settings" (applySettings {
          inherit home lib pkgs;
        });
      in
      lib.mkMerge [
        {
          environment.variables.AGY_CLI_DISABLE_AUTO_UPDATE = "true";
        }
        (
          if platform == "nixos" then
            {
              system.userActivationScripts.antigravitySettings = ''
                if [ "$(${pkgs.coreutils}/bin/id -un)" = ${lib.escapeShellArg user} ]; then
                  ${script}
                fi
              '';
            }
          else
            {
              system.activationScripts.extraActivation.text = lib.mkAfter ''
                /usr/bin/sudo -H -u ${lib.escapeShellArg user} -- ${script}
              '';
            }
        )
      ];
  });
}
