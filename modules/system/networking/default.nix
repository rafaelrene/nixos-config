let
  homeWifiSSID = "Raf";
in
{
  flake.modules = {
    nixos.networking =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        homeZone = pkgs.writeShellApplication {
          name = "assign-home-wifi-zone";
          runtimeInputs = [ config.networking.networkmanager.package ];
          text = builtins.readFile ./home-zone.sh;
        };
      in
      {
        networking = {
          networkmanager = {
            enable = true;
            wifi.powersave = true;
            dispatcherScripts = [
              {
                source = pkgs.writeShellScript "assign-home-wifi-zone-on-connect" ''
                  if [ "$2" = up ]; then
                    ${config.systemd.package}/bin/systemctl --no-block start home-wifi-firewall-zone.service
                  fi
                '';
              }
            ];
          };
          nftables.enable = true;
          firewall.enable = true;
        };

        services = {
          firewalld = {
            enable = true;
            zones.home-lan.target = "ACCEPT";
          };
          avahi = {
            enable = true;
            nssmdns4 = true;
            openFirewall = false;
            publish = {
              enable = true;
              addresses = true;
              workstation = true;
            };
          };
        };
        systemd.services.home-wifi-firewall-zone = {
          description = "Trust the saved home Wi-Fi profile";
          wantedBy = [ "multi-user.target" ];
          after = [
            "NetworkManager.service"
            "firewalld.service"
          ];
          requires = [
            "NetworkManager.service"
            "firewalld.service"
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${lib.getExe homeZone} ${lib.escapeShellArg homeWifiSSID}";
          };
        };
      };

    darwin.networking =
      # PF supports source-network rules; Apple's wildcard anchor preserves OS-managed rules.
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        user = config.workstation.user;
        profile = config.workstation.firewall.homeWifiProfile;
        statusPath = "${config.users.users.${user}.home}/Library/Caches/nixos-workstation-firewall/home";
        wifiDetector =
          pkgs.runCommand "workstation-home-wifi" { nativeBuildInputs = [ pkgs.stdenv.cc ]; }
            ''
              app="$out/Applications/Workstation Wi-Fi.app/Contents"
              mkdir -p "$app/MacOS"
              $CC -fobjc-arc -Wall -Wextra -Werror -Wno-deprecated-declarations \
                -framework AppKit -framework CoreLocation -framework CoreWLAN -framework SystemConfiguration \
                ${./home-wifi.m} -o "$app/MacOS/detector"
              cat > "$app/Info.plist" <<'PLIST'
              <?xml version="1.0" encoding="UTF-8"?>
              <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
              <plist version="1.0"><dict>
                <key>CFBundleIdentifier</key><string>org.nixos.workstation-home-wifi</string>
                <key>CFBundleExecutable</key><string>detector</string>
                <key>CFBundleName</key><string>Workstation Wi-Fi</string>
                <key>CFBundlePackageType</key><string>APPL</string>
                <key>CFBundleVersion</key><string>1</string>
                <key>LSUIElement</key><true/>
                <key>NSLocationUsageDescription</key><string>Identify your authenticated home Wi-Fi for the firewall.</string>
                <key>NSLocationWhenInUseUsageDescription</key><string>Identify your authenticated home Wi-Fi for the firewall.</string>
              </dict></plist>
              PLIST
            '';
        applyFirewall = pkgs.writeShellApplication {
          name = "apply-workstation-firewall";
          runtimeInputs = [
            (pkgs.writeShellApplication {
              name = "workstation-tailnet-rules";
              text = builtins.readFile ./tailnet-rules.sh;
            })
            (pkgs.writeShellApplication {
              name = "workstation-home-rules";
              text = builtins.readFile ./home-rules.sh;
            })
          ];
          text = ''
            workstation_user=${lib.escapeShellArg user}
            home_status_path=${lib.escapeShellArg statusPath}
            home_wifi_profile=${lib.escapeShellArg (if profile == null then "" else profile)}
            home_wifi_pin=/var/lib/nix-darwin/workstation-firewall/home-profile
            ${builtins.readFile ./firewall.sh}
          '';
        };
      in
      {
        options.workstation.firewall.homeWifiProfile = lib.mkOption {
          type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{64}");
          default = null;
          description = "Optional pinned local home Wi-Fi profile; otherwise enroll on the first verified home connection.";
        };
        config = {
          environment.etc."pf.anchors/nixos-workstation".source = ./firewall.pf;
          environment.systemPackages = [ wifiDetector ];
          launchd.user.agents.workstation-home-wifi = {
            serviceConfig = {
              ProgramArguments = [
                "/usr/bin/open"
                "-n"
                "-W"
                "-g"
                "/Applications/Nix Apps/Workstation Wi-Fi.app"
                "--args"
                homeWifiSSID
                (if profile == null then "" else profile)
                statusPath
              ];
              RunAtLoad = true;
              KeepAlive = true;
              ThrottleInterval = 5;
            };
          };
          launchd.daemons.workstation-firewall.serviceConfig = {
            ProgramArguments = [
              "/bin/sh"
              "-c"
              "/bin/wait4path ${lib.getExe applyFirewall} && exec ${lib.getExe applyFirewall}"
            ];
            RunAtLoad = true;
            StartInterval = 2;
            WatchPaths = [ (dirOf statusPath) ];
            KeepAlive.SuccessfulExit = false;
            ThrottleInterval = 1;
            StandardOutPath = "/var/log/nixos-workstation-firewall.log";
            StandardErrorPath = "/var/log/nixos-workstation-firewall.log";
          };
          system.activationScripts.postActivation.text = lib.mkAfter ''
            /bin/launchctl kickstart system/${config.launchd.daemons.workstation-firewall.serviceConfig.Label}
          '';
        };
      };
  };
}
