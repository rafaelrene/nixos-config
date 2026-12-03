{ config, lib, ... }:
let
  inherit (config) features;
in
{
  options.features.t3code.themes = lib.mkOption {
    type = lib.types.functionTo (lib.types.attrsOf lib.types.attrs);
    description = "Generate shared T3 Code themes.";
  };

  config.features.t3code.themes =
    { lib, pkgs }:
    let
      theme = features.theme { inherit lib pkgs; };
      colors = lib.mapAttrs (_: color: "#${color}") theme.colors;
      foreground = "#efedf6";
      mutedForeground = "#8f8e9a";
      plain = {
        # Also accept this file in the desktop's native custom-theme importer.
        version = 1;
        id = "workstation";
        inherit (theme) name;
        appearance = if theme.dark then "dark" else "light";
        canvas = colors.base;
        accent = "#${theme.accentColor}";
        colors = {
          # Match Proserpina's imported palette, including its app-specific shades.
          canvas = colors.base;
          chrome = colors.base;
          toolbar = colors.base;
          toolbarForeground = foreground;
          toolbarBorder = "#44414d";
          toolbarControl = "#37353d";
          toolbarControlForeground = foreground;
          toolbarControlHover = "#44414c";
          surface = colors.mantle;
          surfaceRaised = colors.mantle;
          surfaceOverlay = colors.base;
          inherit (colors) text;
          textMuted = colors.text;
          border = colors.surface2;
          input = colors.base;
          focus = "#${theme.accentColor}";
          accent = "#${theme.accentColor}";
          accentForeground = colors.crust;
          secondary = "#3a3644";
          secondaryForeground = foreground;
          muted = "#2f2d36";
          inherit mutedForeground;
          placeholder = mutedForeground;
          secondaryLabel = mutedForeground;
          iconMuted = mutedForeground;
          error = colors.red;
          errorForeground = "#ff6467";
          errorSurface = "#412432";
          warning = colors.peach;
          warningForeground = "#ffb900";
          warningSurface = "#423227";
          update = "#413956";
          updateForeground = foreground;
          updateSurface = "#444050";
          accentSurface = colors.surface0;
          accentSurfaceForeground = foreground;
          messageSurface = "#4a4557";
          messageForeground = foreground;
          messageAction = "#${theme.accentColor}";
          messageActionForeground = colors.crust;
          messageActionHover = "#785166";
          codeBackground = colors.mantle;
          codeForeground = foreground;
          sidebar = colors.mantle;
          sidebarForeground = colors.text;
          sidebarMutedForeground = "#9b99a2";
          sidebarControlSurface = "#393740";
          sidebarRowHover = "#252535";
          sidebarRowActive = colors.surface0;
          sidebarRowSelected = colors.surface0;
          sidebarBorder = colors.mantle;
          terminalBackground = colors.base;
          terminalForeground = colors.text;
          terminalCursor = colors.rosewater;
          terminalSelection = colors.surface2;
          terminalScrollbar = "#3b3d4f";
          terminalScrollbarHover = "#706e75";
        };
      };
    in
    {
      inherit plain;
      lunarTear = builtins.fromJSON (builtins.readFile ./lunar-tear.json);
      yorha = {
        version = 1;
        id = "workstation-yorha";
        name = "NieR: Automata - YoRHa";
        appearance = "dark";
        canvas = "#17140f";
        accent = "#d6c38e";
        colors = {
          canvas = "#17140f";
          chrome = "#13110d";
          toolbar = "#13110d";
          toolbarForeground = "#ebe4d1";
          toolbarBorder = "#3a3428";
          toolbarControl = "#2a251d";
          toolbarControlForeground = "#ebe4d1";
          toolbarControlHover = "#383126";
          surface = "#1f1b15";
          surfaceRaised = "#26211a";
          surfaceOverlay = "#2c271f";
          text = "#ebe4d1";
          textMuted = "#cdc5af";
          border = "#6e6452";
          input = "#211d16";
          focus = "#d6c38e";
          accent = "#d6c38e";
          accentForeground = "#1a160f";
          secondary = "#2f2920";
          secondaryForeground = "#ebe4d1";
          muted = "#27221a";
          mutedForeground = "#aba28b";
          placeholder = "#a1987f";
          secondaryLabel = "#aba28b";
          iconMuted = "#a1987f";
          error = "#e5675a";
          errorForeground = "#ff9a8d";
          errorSurface = "#3a1d18";
          warning = "#e0b050";
          warningForeground = "#f0c873";
          warningSurface = "#352a14";
          update = "#2f2a1f";
          updateForeground = "#ebe4d1";
          updateSurface = "#3a3326";
          accentSurface = "#322b1e";
          accentSurfaceForeground = "#efe3c0";
          messageSurface = "#3a3326";
          messageForeground = "#f2ebd8";
          messageAction = "#d6c38e";
          messageActionForeground = "#1a160f";
          messageActionHover = "#e6d6a8";
          codeBackground = "#13110d";
          codeForeground = "#e5dec9";
          searchMatchBackground = "#55462a";
          searchMatchForeground = "#f7ecc9";
          searchMatchActiveBackground = "#d6c38e";
          searchMatchActiveForeground = "#1a160f";
          sidebar = "#12100c";
          sidebarForeground = "#e5dec9";
          sidebarMutedForeground = "#a99f88";
          sidebarControlSurface = "#262119";
          sidebarRowHover = "#2a251d";
          sidebarRowActive = "#3a3326";
          sidebarRowSelected = "#3a3326";
          sidebarBorder = "#2f2920";
          terminalBackground = "#13110d";
          terminalForeground = "#e5dec9";
          terminalCursor = "#d6c38e";
          terminalSelection = "#3f3728";
          terminalScrollbar = "#2f2920";
          terminalScrollbarHover = "#6e6452";
        };
        css = ''
          [data-workspace-area="conversation"] {
            background: var(--theme-background-image, none) center / cover no-repeat #17140f;
          }
          @media (max-width: 40rem) and (min-aspect-ratio: 8/9) {
            [data-workspace-area="conversation"] {
              background-size: 200% auto;
            }
          }
          @media (min-width: 48rem) and (min-height: 42rem) {
            [data-workspace-area="conversation"]:not(:has([data-timeline-row-kind]))
              + [data-workspace-area="composer"]:has(h1) {
              padding-bottom: 1.5rem;
            }
            [data-workspace-area="conversation"]:not(:has([data-timeline-row-kind]))
              + [data-workspace-area="composer"]:has(h1)::before {
              flex: 1 1 0;
            }
          }
          [data-workspace-area="conversation"]:has([data-timeline-row-kind]) {
            isolation: isolate;
          }
          [data-workspace-area="conversation"]:has([data-timeline-row-kind])::before {
            content: "";
            position: absolute;
            inset: 0;
            z-index: -1;
            pointer-events: none;
            background: rgb(22 19 14 / .42);
            backdrop-filter: blur(8px);
          }
          @supports not (backdrop-filter: blur(8px)) {
            [data-workspace-area="conversation"]:has([data-timeline-row-kind])::before {
              background: rgb(22 19 14 / .62);
            }
          }
          [data-chat-header] {
            border-bottom: 1px solid rgb(214 195 142 / .16);
          }
          /* T3 and Pierre both mix change colors into the code surface. */
          .diff-render-surface diffs-container {
            --appearance-contrast-boost: 240%;
            --diffs-addition-color-override: color-mix(in srgb, var(--diff-addition) 32%, #17140f);
            --diffs-deletion-color-override: color-mix(in srgb, var(--diff-deletion) 32%, #17140f);
            --diffs-fg-number-addition-override: var(--diff-addition-foreground);
            --diffs-fg-number-deletion-override: var(--diff-deletion-foreground);
          }
          :root:not([data-diff-color-scheme="blue-orange"]) .diff-render-surface diffs-container {
            --diff-addition: #79ffa2;
            --diff-deletion: #ffa098;
          }
          [data-user-message-bubble] {
            border-radius: 10px;
            border: 1px solid rgb(214 195 142 / .2);
          }
          .chat-markdown-codeblock {
            border-radius: 8px;
          }
          [data-slot="composer-host"] {
            background: rgb(33 29 22 / .9);
            backdrop-filter: blur(16px);
            --chat-composer-outline: #5e5546;
            border-radius: 10px;
          }
          [data-slot="composer-host"]:focus-within {
            --chat-composer-outline: #d6c38e;
            outline: 1px solid #d6c38e;
            outline-offset: -1px;
            box-shadow: 0 0 0 3px rgb(214 195 142 / .24);
          }
          [data-thread-item] {
            border-radius: 8px;
          }
          [data-thread-item]:hover {
            box-shadow: inset 0 0 0 1px rgb(214 195 142 / .2);
          }
        '';
      };
    };
}
