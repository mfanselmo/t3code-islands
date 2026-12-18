---
name: t3code-islands
description: Architecture, JetBrains Islands styling, 5-part IDE layout, local build/sync workflow, and manual GitHub Pages/Release publishing rules for mfanselmo/t3code-islands.
---

# T3 Code Islands Custom Frontend

Use this skill whenever editing, updating, debugging, or publishing Martin’s custom T3 Code desktop
frontend (`mfanselmo/t3code-islands`, local path `/Users/buda/projects/t3code-custom-frontend`).

## Key Files

- `apps/web/src/islands/islands.css` — JetBrains Islands layout engine (`#26282e` dark / `#ebecf0`
  light sea, `#191a1c` / `#ffffff` floating `11px` islands, `7px` gutters, `:focus-within` JetBrains
  Blue rim, compact main thread view padding).
- `apps/web/src/islands/islandsPreference.ts` — `localStorage`-backed toggles for `Islands layout`
  (`t3code:islands-ui:v1`) and `IDE layout (Code center)` (`t3code:ide-layout:v1`), both default
  `true`.
- `apps/web/src/islands/IdeCodeCenterPanel.tsx` — Center Code island with open file tabs, left
  `FileExplorerPane`, and in-panel single-file `DiffPanel` toggle.
- `apps/web/src/islands/IdeRightColumnShell.tsx` — Resizable right column with Main Chat on top and
  Others (Diff, Browser, PRs, Issues, Device, Subagents, Side Chat, panel Terminals) underneath.
- `apps/web/src/islands/jetbrainsIslandsTheme.ts` & `pages/theme.json` — Keep these in sync for the
  `jetbrains-islands` dark/light theme.
- `scripts/update-custom-frontend.sh` — Syncs local `main` onto the installed T3 Code Nightly tag
  (`v<version>`), runs `vp i` if manifests changed, and rebuilds `apps/web/dist`. Backed by a daily
  macOS LaunchAgent (`local.t3code-custom-frontend.update`).
- `scripts/publish-release.sh` — Builds `apps/web` with `T3CODE_WEB_SOURCEMAP=false`, publishes a
  GitHub Release `.tar.gz` to `mfanselmo/t3code-islands`, and updates `pages/manifest.json`.
- `pages/` & `.github/workflows/pages.yml` — GitHub Pages site (`index.html`, `llms.txt`,
  `update.sh`, `theme.json`, `manifest.json`) hosted at `https://mfanselmo.github.io/t3code-islands/`.

## Guardrails

1. **Minimal upstream diffs:** Isolate new code in `apps/web/src/islands/` so rebases onto upstream
   `pingdotgg/t3code` Nightly tags stay clean. Never push to `upstream`.
2. **Preserve the 5-part IDE layout:**
   - Left: Threads
   - Center top: Files + left File Explorer (and in-panel Diff with left changed-files tree + single
     selected file diff on the right)
   - Center bottom: Terminal drawer
   - Right top: Main Chat (tight padding)
   - Right bottom: Others (collapses cleanly when no non-file tabs are open)
3. **Always rebuild `apps/web/dist`** (`cd apps/web && vp build`) after UI changes if the user is
   pointing T3 Code at the built folder.
4. **Lint checks:** Wrap visible text in `<T>` / `` gt`...` ``, use `SharedTooltipTrigger` instead
   of native `title`, avoid restyling `<Button>` color/typography classes, and respect
   `exactOptionalPropertyTypes: true`.
5. **Publishing cadence:** Releases stay manual. After every ~3–5 meaningful UI commits since the
   last `pages/manifest.json` update, ask the user if they want to run
   `./scripts/publish-release.sh` and push the updated manifest.
