{
  config,
  inputs,
  withSystem,
  ...
}:
let
  inherit (config) features;
in
{
  flake.modules.darwin.omniwm =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      unstable = withSystem pkgs.stdenv.hostPlatform.system ({ unstable, ... }: unstable);
      # Track canary until a stable release includes native widgets.workspaces.hideInactiveIcons.
      release = lib.findFirst (cask: cask.token == "omniwm@canary") (throw "OmniWM canary is missing") (
        builtins.fromJSON (builtins.readFile (inputs.current-casks + "/cask.json"))
      );
      package = unstable.omniwm.overrideAttrs {
        version = "canary-${release.version}";
        src = pkgs.fetchurl {
          inherit (release) url sha256;
        };
      };
      home = config.users.users.${config.system.primaryUser}.home;
      settings = features.omniwm.settings { inherit lib pkgs; };
      settingsFile = (pkgs.formats.lua { }).generate "omniwm-settings.luau" settings;
      shellFile = (pkgs.formats.lua { }).generate "omniwm-shell.luau" {
        profiles.default = {
          leading = [
            "apple-menu"
            "app-menu"
            "omniwm"
            "workspaces"
          ];
          center = [ ];
          trailing = [
            "media"
            "notifications"
            "volume"
            "wifi"
            "battery-details"
            "control-center"
            "clock"
          ];
          workspaceBar = {
            position = "overlappingMenuBar";
            fullWidth = true;
            height = 28;
            reserveLayoutSpace = true;
            systemStatsButton = false;
          };
          widgets.workspaces.hideInactiveIcons = true;
        };
      };
      installSettings = features.shell.darwinApplication {
        inherit pkgs;
        name = "install-omniwm-settings";
        text = ''
          directory=$1
          ${pkgs.coreutils}/bin/mkdir -p "$directory/shell/widgets/media"
          # Remove previously installed patched widgets so OmniWM uses its built-in widgets.
          ${pkgs.coreutils}/bin/rm -rf \
            "$directory/shell/widgets/workspaces" \
            "$directory/shell/widgets/notifications"
          install_file() {
            source=$1
            destination=$2
            if [[ -f "$destination" && ! -L "$destination" && $(/usr/bin/stat -f %Lp "$destination") == 600 ]] && /usr/bin/cmp -s "$source" "$destination"; then
              return 0
            fi
            temporary=$(${pkgs.coreutils}/bin/mktemp "$destination.XXXXXX")
            ${pkgs.coreutils}/bin/install -m 600 "$source" "$temporary"
            ${pkgs.coreutils}/bin/mv -fT "$temporary" "$destination"
          }
          install_file ${settingsFile} "$directory/settings.luau"
          install_file ${shellFile} "$directory/shell/shell.luau"
          install_file ${./media-widget.luau} "$directory/shell/widgets/media/init.luau"
        '';
      };
      # IDs in com.apple.symbolichotkeys.
      disabledSymbolicHotkeys =
        # Previous choices: accessibility zoom and contrast, Dock hiding, input
        # sources, and Spotlight's Command+Space, which Raycast uses.
        lib.range 15 26
        ++ [
          52
          60
          61
          64
          65
          164
        ]
        # Keep native Mission Control, app windows, and space switching off.
        ++ lib.range 32 35
        ++ lib.range 79 82
        # "Switch to Desktop 1-10" used Option+digits.
        ++ lib.range 118 127;
    in
    {
      environment.systemPackages = [ package ];

      launchd.user.agents.omniwm.serviceConfig = {
        # Use the installed, signed copy so macOS permissions have a stable app path.
        ProgramArguments = [ "/Applications/Nix Apps/OmniWM.app/Contents/MacOS/OmniWM" ];
        # Reload the agent when either the package or declared settings change.
        EnvironmentVariables = {
          OMNIWM_PACKAGE = toString package;
          OMNIWM_SETTINGS = toString settingsFile;
          OMNIWM_SHELL = toString shellFile;
          OMNIWM_MEDIA_WIDGET = toString ./media-widget.luau;
        };
        RunAtLoad = true;
        KeepAlive.Crashed = true;
        ProcessType = "Interactive";
        LimitLoadToSessionType = "Aqua";
        ThrottleInterval = 10;
        StandardOutPath = "${home}/.local/state/nix-darwin/omniwm.log";
        StandardErrorPath = "${home}/.local/state/nix-darwin/omniwm.log";
      };

      system = {
        # Keep settings writable for OmniWM's editor; Nix reapplies declared values.
        activationScripts.extraActivation.text = lib.mkAfter ''
          ${lib.escapeShellArgs [
            "/usr/bin/sudo"
            "-H"
            "-u"
            config.system.primaryUser
            "--"
            (lib.getExe installSettings)
            "${home}/.config/omniwm"
          ]}
        '';

        defaults = {
          NSGlobalDomain.AppleSpacesSwitchOnActivate = false;
          # Nix owns the whole list; unlisted shortcuts revert to macOS defaults.
          # macOS applies changes at the next login.
          CustomUserPreferences."com.apple.symbolichotkeys".AppleSymbolicHotKeys =
            lib.genAttrs (map toString disabledSymbolicHotkeys)
              (_: {
                enabled = false;
              });
          spaces.spans-displays = false;
          dock = {
            autohide = true;
            mru-spaces = false;
            showMissionControlGestureEnabled = false;
            showAppExposeGestureEnabled = false;
          };
          # OmniWM owns three-finger scrolling/workspaces and four-finger overview.
          trackpad = {
            TrackpadThreeFingerDrag = false;
            TrackpadThreeFingerHorizSwipeGesture = 0;
            TrackpadThreeFingerVertSwipeGesture = 0;
            TrackpadFourFingerHorizSwipeGesture = 0;
            TrackpadFourFingerVertSwipeGesture = 0;
          };
        };
      };
    };
}
