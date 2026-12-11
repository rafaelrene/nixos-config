{
  flake.modules.darwin.safari =
    { config, lib, ... }:
    {
      system.defaults.CustomUserPreferences = {
        "com.apple.Safari" = {
          IncludeDevelopMenu = true;
          WebKitDeveloperExtrasEnabledPreferenceKey = true;
          "WebKitPreferences.developerExtrasEnabled" = true;
        };
        "com.apple.Safari.SandboxBroker".ShowDevelopMenu = true;
      };

      system.activationScripts.postActivation.text = lib.mkAfter ''
        SUDO_USER=${lib.escapeShellArg config.system.primaryUser} /usr/bin/safaridriver --enable || exit $?
      '';
    };
}
