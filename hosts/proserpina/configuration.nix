{
  config,
  inputs,
  lib,
  ...
}:
let
  modules = config.features.modulesFor "darwin";
in
{
  flake.darwinConfigurations.Proserpina = inputs.nix-darwin.lib.darwinSystem {
    modules = [ modules.proserpina ];
  };
  flake.modules.darwin.proserpina = {
    imports = [
      modules.mac-workstation
      modules.headful
    ];

    nixpkgs.hostPlatform = "aarch64-darwin";
    nix.settings = {
      min-free = lib.mkForce (40 * 1024 * 1024 * 1024);
      max-free = lib.mkForce (60 * 1024 * 1024 * 1024);
    };
    system.stateVersion = 6;
    users.users.rafael.openssh.authorizedKeys.keyFiles = [
      ../../modules/applications/openssh/proserpina.pub
    ];
    networking = {
      hostName = "Proserpina";
      localHostName = "Proserpina";
      computerName = "proserpina";
    };
    workstation = {
      user = "rafael";
      nix.generationRetention = {
        system = 2;
        active = 3;
      };
      desktop.sessionPolicy = "manual-lock";
      firewall.homeWifiProfile = "dd6db8c2350d7f45f48cb775fc24a6490d49729376eb080e87f961b2892b4ff8";
    };
  };
}
