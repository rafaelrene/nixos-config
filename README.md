# Workstation configuration

Personal Nix configuration for operating systems, desktops, applications,
development tools, and coding agents across three machines:

- **Othinus:** NixOS with Niri, DankMaterialShell, and Vicinae.
- **Proserpina:** macOS with nix-darwin, OmniWM, and Raycast.
- **Nephtys:** Mac mini for remote coding agents with automatic login and a smaller desktop setup.

## Features

- Shared Catppuccin theme, Ghostty terminal, Zsh shell, and Neovim configuration.
- Development environments with Devenv, Git tooling, and command-line utilities.
- Full Xcode, the Metal toolchain and prebuilt Unreal Engine 5.9 on Nephtys.
- T3 Code, Codex, Claude Code, and Antigravity with shared agent skills.
- Native desktop applications, web app launchers, and local dictation on macOS.
- Managed macOS app associations, login utilities, wallpaper, Finder defaults,
  and idle sleep prevention on AC and battery power.
- SSH key provisioning, trusted home Wi-Fi and Tailnet access, and default-deny
  inbound firewall rules on other networks; filesystem snapshots on Othinus.
- Persistent personal Rex servers connected through Rex's built-in Tailscale.

## Architecture

The repository uses flake-parts and the dendritic pattern, without Home Manager.
Import-tree discovers the flake-parts modules.

- [Application modules](modules/applications/) expose individually selectable apps.
- [Profiles](profiles/) compose app modules and other bundles into shared and
  platform selections.
- [Hosts](hosts/) select bundles and declare hardware and machine-specific settings.
- [Themes](themes/) provide the shared palette.

Linux and macOS have separate Nixpkgs pins and explicit platform differences.
Git, Ghostty, Neovim, SSH, and agent settings support live editing from the checkout.
Local package definitions are also available as flake package outputs.

## Updates and rebuilds

| Command | Action |
| ------- | ------ |
| `ns` | Build and switch the system, then activate staged coding agents and T3 Code. |
| `ns -u` / `ns --upgrade-packages` | Update inputs and stage releases, then build, switch, and activate. |

Both modes accept a checkout path, such as `ns -u /path/to/nixos-config`.
Without one, it uses the configured main checkout.
Both first fetch and fast-forward the checkout when it has an upstream.
On Nephtys, both install and select the Xcode release pinned by Nixpkgs through
`xcodes` and install Epic’s prebuilt Unreal Engine 5.9 through Legendary.
Apple and Epic may prompt for sign-in. `ns -u` refreshes the Xcode pin and
installs Unreal Engine patches within 5.9.
Local branches without an upstream and detached worktrees build as they are.
Nix update and rebuild commands reuse the GitHub CLI login when available.
T3 updates select one official nightly with matching server and desktop artifacts
for all machines. Background updates notify only on failure.
Both `ns` modes notify when a password is needed and when the run finishes.
Codex, Claude Code, Antigravity, and T3 Code stage and activate independently.

Devenv tracks upstream `main` and updates with `nup` and `nups`.

Coding agents and T3 Code receive scheduled Nix updates. Other applications update
manually through Nix. `ns -u` refreshes the frontend-design and Modern Web Guidance skills.
Built-in application updaters are disabled where supported;
apps manage their own plugins, extensions, tools, and content.

`ns -u` updates Nix-managed CA certificates along with applications and runtimes.
Applications with embedded trust stores receive fixes through their releases.
Restart running applications after updating. macOS updates and environments
managed separately by projects or uv remain separate update responsibilities.

Development checks are documented in [AGENTS.md](AGENTS.md).
