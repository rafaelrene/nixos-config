{
  flake.modules.darwin.desktop-unattended =
    { config, lib, ... }:
    let
      unattended = config.workstation.desktop.sessionPolicy == "unattended";
    in
    {
      options.workstation.desktop.sessionPolicy = lib.mkOption {
        type = lib.types.enum [
          "unattended"
          "manual-lock"
        ];
        default = "manual-lock";
        description = "Use automatic login without locking, or password login with manual locking and no idle lock.";
      };
      config = {
        workstation.desktop.loginUtilities = !unattended;
        system.defaults = {
          loginwindow.autoLoginUser = if unattended then config.system.primaryUser else null;
          screensaver = {
            askForPassword = !unattended;
            askForPasswordDelay = 0;
          };
          CustomSystemPreferences."com.apple.loginwindow" = {
            DisableScreenLockImmediate = unattended;
            autoLogoutDelay = 0;
          };
          CustomUserPreferences = {
            "com.apple.loginwindow" = {
              DisableScreenLockImmediate = unattended;
              TALLogoutSavesState = false;
            };
            NSGlobalDomain = {
              ApplePersistence = false;
              NSQuitAlwaysKeepsWindows = false;
            };
            "com.apple.screensaver" = {
              idleTime = 0;
              askForPassword = if unattended then 0 else 1;
              askForPasswordDelay = 0;
            };
          };
        };
        system.activationScripts.postActivation.text = lib.mkAfter ''
          if [[ "$(/usr/bin/dscl . -mcxread /Computers/localhost com.apple.loginwindow DisableScreenLockImmediate 2>/dev/null || true)" != $'State: always\nValue: ${
            if unattended then "1" else "0"
          }' ]]; then
            /usr/bin/dscl . -mcxset /Computers/localhost \
              com.apple.loginwindow DisableScreenLockImmediate always -bool ${lib.boolToString unattended}
            /usr/bin/mcxrefresh -n ${lib.escapeShellArg config.system.primaryUser}
          fi
          /usr/bin/sudo -H -u ${lib.escapeShellArg config.system.primaryUser} -- /bin/bash -e <<'PREFERENCES'
          set_preference() {
            if [[ $(/usr/bin/defaults -currentHost read "$1" "$2" 2>/dev/null || true) != "$4" ]]; then
              /usr/bin/defaults -currentHost write "$1" "$2" "$3" "$4"
            fi
          }
          set_preference com.apple.screensaver idleTime -int 0
          set_preference com.apple.screensaver askForPassword -bool ${if unattended then "0" else "1"}
          set_preference com.apple.screensaver askForPasswordDelay -int 0
          set_preference com.apple.loginwindow TALLogoutSavesState -bool 0
          PREFERENCES
          ${lib.optionalString (!unattended) ''
            if /usr/bin/defaults read /Library/Preferences/com.apple.loginwindow autoLoginUser >/dev/null 2>&1; then
              /usr/bin/defaults delete /Library/Preferences/com.apple.loginwindow autoLoginUser
            fi
            /bin/rm -f /etc/kcpassword
          ''}
        '';
      };
    };
}
