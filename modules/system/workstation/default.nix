{ config, ... }:
{
  flake.modules = {
    generic.workstation-options = { lib, ... }: {
      options.workstation = {
        user = lib.mkOption {
          type = lib.types.str;
          description = "User whose workstation applications are managed.";
        };
        checkout = lib.mkOption {
          type = lib.types.str;
          description = "Absolute path to the editable workstation checkout.";
        };
        codeRoot = lib.mkOption {
          type = lib.types.str;
          description = "Default directory for projects.";
        };
        worktreesRoot = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional custom directory for T3 Code and picker git worktrees.";
        };
      };
    };
    nixos.workstation-options.imports = [
      (config.features.modulesFor "generic").workstation-options
    ];
    darwin.workstation-options.imports = [
      (config.features.modulesFor "generic").workstation-options
    ];
  };
}
