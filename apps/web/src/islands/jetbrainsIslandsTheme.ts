/**
 * JetBrains Islands theme definition (Dark default + Light variant)
 * Modeled after JetBrains IDEs' Islands Dark / Islands Light UI:
 * - Cool slate-charcoal sea (`#26282e`) framing deep obsidian islands (`#191a1c`)
 * - Signature JetBrains Blue (`#3574f0`) focus rings, active tabs, and selection tints
 */
export const JETBRAINS_ISLANDS_THEME_ID = "jetbrains-islands" as const;

export const JETBRAINS_ISLANDS_THEME = {
  version: 1,
  name: "JetBrains Islands",
  appearance: "dark" as const,
  colors: {
    canvas: "#191a1c",
    chrome: "#26282e",
    toolbar: "#191a1c",
    toolbarForeground: "#dfe1e5",
    toolbarBorder: "#32343a",
    toolbarControl: "#23252a",
    toolbarControlForeground: "#dfe1e5",
    toolbarControlHover: "#2b2d34",
    surface: "#1e1f22",
    surfaceRaised: "#23252a",
    surfaceOverlay: "#23252a",
    text: "#dfe1e5",
    textMuted: "#868a91",
    border: "#32343a",
    input: "#3e4148",
    focus: "#3574f0",
    accent: "#3574f0",
    accentForeground: "#ffffff",
    secondary: "#23252a",
    secondaryForeground: "#dfe1e5",
    muted: "#202226",
    mutedForeground: "#868a91",
    placeholder: "#6f737a",
    secondaryLabel: "#868a91",
    iconMuted: "#868a91",
    error: "#f75464",
    errorForeground: "#ff7a87",
    errorSurface: "#362024",
    warning: "#f2c55c",
    warningForeground: "#f7d47c",
    warningSurface: "#352e1d",
    update: "#3574f0",
    updateForeground: "#6b9bfa",
    updateSurface: "#1f2c46",
    accentSurface: "#22304b",
    accentSurfaceForeground: "#dfe1e5",
    messageSurface: "#26282e",
    messageForeground: "#dfe1e5",
    messageAction: "#3574f0",
    messageActionForeground: "#ffffff",
    messageActionHover: "#4682fa",
    codeBackground: "#1e1f22",
    codeForeground: "#dfe1e5",
    searchMatchBackground: "#3d5a80",
    searchMatchForeground: "#ffffff",
    searchMatchActiveBackground: "#3574f0",
    searchMatchActiveForeground: "#ffffff",
    sidebar: "#191a1c",
    sidebarForeground: "#dfe1e5",
    sidebarMutedForeground: "#868a91",
    sidebarControlSurface: "#23252a",
    sidebarRowHover: "#23252a",
    sidebarRowActive: "#2b2f3a",
    sidebarRowSelected: "#22304b",
    sidebarBorder: "#32343a",
    terminalBackground: "#191a1c",
    terminalForeground: "#dfe1e5",
    terminalCursor: "#548af7",
    terminalSelection: "#214283",
    terminalScrollbar: "#393b40",
    terminalScrollbarHover: "#4e5157",
  },
  variants: {
    light: {
      canvas: "#ffffff",
      chrome: "#ebecf0",
      toolbar: "#ffffff",
      toolbarForeground: "#1e1f22",
      toolbarBorder: "#d8dae0",
      toolbarControl: "#f7f8fa",
      toolbarControlForeground: "#1e1f22",
      toolbarControlHover: "#ebecf0",
      surface: "#ffffff",
      surfaceRaised: "#f7f8fa",
      surfaceOverlay: "#ffffff",
      text: "#1e1f22",
      textMuted: "#6c707e",
      border: "#d8dae0",
      input: "#c9ccd6",
      focus: "#3574f0",
      accent: "#3574f0",
      accentForeground: "#ffffff",
      secondary: "#f7f8fa",
      secondaryForeground: "#1e1f22",
      muted: "#f2f3f7",
      mutedForeground: "#6c707e",
      placeholder: "#818594",
      secondaryLabel: "#6c707e",
      iconMuted: "#6c707e",
      error: "#e53935",
      errorForeground: "#c62828",
      errorSurface: "#fdecec",
      warning: "#e08e00",
      warningForeground: "#9e6200",
      warningSurface: "#fdf5e6",
      update: "#3574f0",
      updateForeground: "#2e65d6",
      updateSurface: "#e7effe",
      accentSurface: "#d4e2ff",
      accentSurfaceForeground: "#1e1f22",
      messageSurface: "#f2f4f8",
      messageForeground: "#1e1f22",
      messageAction: "#3574f0",
      messageActionForeground: "#ffffff",
      messageActionHover: "#2e65d6",
      codeBackground: "#f7f8fa",
      codeForeground: "#1e1f22",
      searchMatchBackground: "#ffe394",
      searchMatchForeground: "#1e1f22",
      searchMatchActiveBackground: "#3574f0",
      searchMatchActiveForeground: "#ffffff",
      sidebar: "#ffffff",
      sidebarForeground: "#1e1f22",
      sidebarMutedForeground: "#6c707e",
      sidebarControlSurface: "#f2f3f7",
      sidebarRowHover: "#f2f4f8",
      sidebarRowActive: "#e8eefc",
      sidebarRowSelected: "#d4e2ff",
      sidebarBorder: "#d8dae0",
      terminalBackground: "#ffffff",
      terminalForeground: "#1e1f22",
      terminalCursor: "#3574f0",
      terminalSelection: "#c7dbff",
      terminalScrollbar: "#d3d5db",
      terminalScrollbarHover: "#b6b9c2",
    },
  },
  css: `/* JetBrains Islands theme overrides */
html.dark {
  --islands-sea: #26282e;
  --islands-surface: #191a1c;
  --islands-sidebar-surface: #191a1c;
  --islands-border: #35373d;
  --islands-divider: rgba(255, 255, 255, 0.07);
  --islands-focus-border: rgba(84, 138, 247, 0.55);
}

html:not(.dark) {
  --islands-sea: #ebecf0;
  --islands-surface: #ffffff;
  --islands-sidebar-surface: #ffffff;
  --islands-border: #d5d8df;
  --islands-divider: rgba(0, 0, 0, 0.07);
  --islands-focus-border: rgba(53, 116, 240, 0.55);
}

html.dark [data-thread-item][data-active="true"],
html.dark [data-thread-item][aria-current="page"] {
  background-color: #22304b !important;
  box-shadow: inset 0 0 0 1px rgba(84, 138, 247, 0.28);
}

html:not(.dark) [data-thread-item][data-active="true"],
html:not(.dark) [data-thread-item][aria-current="page"] {
  background-color: #d4e2ff !important;
  box-shadow: inset 0 0 0 1px rgba(53, 116, 240, 0.25);
}

html.dark .chat-markdown code:not(pre code) {
  background-color: rgba(53, 116, 240, 0.16);
  border: 1px solid rgba(84, 138, 247, 0.24);
  color: #b7d0ff;
}
`,
};
