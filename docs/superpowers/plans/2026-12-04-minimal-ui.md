# Minimal Picker UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the opt-in minimal skwd-wall picker from `docs/superpowers/specs/2026-12-04-minimal-ui-design.md`:
full-screen backdrop preview, a left icon rail with slide-out panels, and a faded scrolling grid. It uses matugen colours
and has config toggles.

**Architecture:** A new frontend under `qml/minimal/`. `MinimalSelector.qml` (a Scope with the same public API as
`qml/wallpaper/WallpaperSelector.qml`) owns the services and windows. All visual content lives in `MinimalScene.qml`
(a plain Item), so an offscreen preview harness can render the scene to PNG without a Wayland layer surface.
Pure logic (config normalisation, colour mapping, grid keyboard navigation, rail items) lives in
`qml/minimal/MinimalLogic.js` and is unit-tested in the existing `tests/qs` harness. `shell.qml` picks the classic
or minimal selector from `Config.selectorUi`.

**Tech Stack:** Quickshell 0.3.2, Qt 6 QML (QtQuick, QtQuick.Effects), the existing skwd-wall services and DaemonClient.

## Global Constraints
- Upstream files change as little as possible: `shell.qml` (loader source), `qml/Config.qml` (new keys), `lint.sh` and `tests/qs/shell.qml` (new files/tests). Everything else is new under `qml/minimal/`.
- Default `selectorUi` is `"classic"`. Minimal is opt-in via `"selectorUi": "minimal"`.
- Applying goes through `service.applyStatic/applyVideo/applyWE` only (keeps the daemon's `skwd.wall.applied` event).
- Colours come from `~/.config/quickshell/lockscreen/colors.json` (override: `minimalUi.colorsFile`), and the file is watched.
- Font: `JetBrainsMono Nerd Font`. Radii: thumbnails 12, panels 18.
- Testing must never open focus-stealing windows: use `tests/run.sh` (offscreen) and `tests/preview/run.sh` (offscreen PNG).

## File map
| File | Responsibility |
|---|---|
| `qml/minimal/MinimalLogic.js` | Pure functions: `normalizeConfig`, `mapMatugen`, `gridNav`, `railItems` |
| `qml/minimal/MatugenColors.qml` | QtObject with Colors.qml's property names, filled from the matugen JSON |
| `qml/minimal/MinimalSelector.qml` | Scope: services, PanelWindow on the main monitor, cover windows on the others, apply/close |
| `qml/minimal/MinimalScene.qml` | All UI: Backdrop + IconRail + SidePanel + WallGrid + sheets + context menu + key handling |
| `qml/minimal/Backdrop.qml` | Two-image crossfade of the selected wallpaper plus a tint |
| `qml/minimal/IconRail.qml` | Vertical frosted rail of icon buttons (data driven from `railItems`) |
| `qml/minimal/RailButton.qml` | One icon button with active state and tooltip |
| `qml/minimal/SidePanel.qml` | Slide-out container (title + content) for the filter and audio panels |
| `qml/minimal/FilterPanel.qml` | Type, sort, favourites, folder (existing FolderFilter), tag search (existing TagCloud) |
| `qml/minimal/AudioPanel.qml` | Mute toggle + volume slider via DaemonClient.setAudio |
| `qml/minimal/Sheet.qml` | Centred frosted sheet that hosts the Wallhaven, Steam, Settings and Effects components |
| `qml/minimal/WallGrid.qml` | GridView with top/bottom fade mask, selection, hover, click/right-click signals |
| `qml/minimal/ThumbMenu.qml` | Right-click menu: favourite, apply to monitors, open tags |
| `tests/preview/shell.qml`, `tests/preview/run.sh` | Offscreen render of MinimalScene to a PNG with real daemon data, apply disabled |

---

### Task 1: Load the UI from the clone (systemd drop-in)
**Files:** Create `~/.config/systemd/user/skwd-daemon.service.d/override.conf`.
- [ ] Write:
```ini
[Service]
Environment=SKWD_WALL_INSTALL=%h/Documents/projects/skwd-wall
```
- [ ] `systemctl --user daemon-reload && systemctl --user restart skwd-daemon`
- [ ] Verify: `tr '\0' '\n' < /proc/$(systemctl --user show -p MainPID --value skwd-daemon)/environ | grep SKWD_WALL_INSTALL` prints the clone path, and the current wallpaper still shows (awww-daemon is a separate process).
- [ ] Revert command (document it in the notes): `rm -r ~/.config/systemd/user/skwd-daemon.service.d && systemctl --user daemon-reload && systemctl --user restart skwd-daemon`.

### Task 2: Pure logic module + unit tests
**Files:** Create `qml/minimal/MinimalLogic.js`. Modify `tests/qs/shell.qml` (add `testMinimalLogic`).

**Interfaces (Produces):**
- `normalizeConfig(data) -> {selectorUi, colorsFile, rail:{side,filter,wallhaven,steam,random,lightDark,effects,audio,settings}, coverOtherMonitors, previewOnSelect, grid:{columns,thumbHeight}}`.
  Defaults: selectorUi "classic"; colorsFile "~/.config/quickshell/lockscreen/colors.json"; every rail flag true; side "left";
  coverOtherMonitors true; previewOnSelect true; columns 5 (clamped 2..10); thumbHeight 180 (clamped 80..400).
  Settings is always true (it can't be switched off, otherwise there's no way back).
- `mapMatugen(json) -> object` with keys primary, primaryText, primaryContainer, primaryContainerText, secondary, tertiary,
  surface, surfaceText, surfaceVariant, surfaceVariantText, surfaceContainer, surfaceContainerHigh, outline, error, background,
  backgroundText, shadow. Source keys: primary, on_primary, primary_container, on_primary_container, secondary, tertiary,
  surface, on_surface, surface_variant (fallback surface_container_high), on_surface_variant, surface_container,
  surface_container_high, outline, error. Missing keys are left out (the caller keeps its fallback).
- `gridNav(index, key, columns, count) -> int` where key is "left" | "right" | "up" | "down" | "home" | "end" | "pageup" | "pagedown".
  It clamps to [0, count-1] and returns -1 when count == 0. A page is 3 rows.
- `railItems(rail) -> [{id, icon, label, kind}]` in the order filter, wallhaven, steam, random, lightDark, effects, audio, then a
  `{id:"spacer"}`, then settings. kind is "panel" (filter, audio), "sheet" (wallhaven, steam, effects, settings) or "action" (random, lightDark).
  Disabled items are left out.

- [ ] Write the tests (in `tests/qs/shell.qml`, loading the JS via a tiny QtObject that imports it), run `tests/run.sh`, and confirm they FAIL to load.
- [ ] Implement `MinimalLogic.js` (`.pragma library`).
- [ ] Run `tests/run.sh` and expect `QMLTEST PASS`.
- [ ] Commit: "minimal: add pure logic module with tests".

### Task 3: Config keys + MatugenColors
**Files:** Modify `qml/Config.qml` (add `selectorUi`, `minimalUi` from `MinimalLogic.normalizeConfig(_data)`).
Create `qml/minimal/MatugenColors.qml`.
- `Config.minimalUi` is a readonly var holding the normalized object, and `Config.selectorUi` is a string.
- `MatugenColors` has the same color properties as `qml/Colors.qml` (so existing panels accept it as `colors`), plus
  `surfaceContainerHigh`. A `FileView` on `Config._resolve(Config.minimalUi.colorsFile)` with watchChanges reloads it and
  `_apply()` assigns from `mapMatugen`. Fallbacks are the current lockscreen values (primary #9499b2, surface #131315, ...).
- [ ] Test: in `tests/qs`, a MatugenColors created with a temp JSON path gets `primary` equal to the file's value
  (FileView loads async, so check with a Timer, or call `_applyText(text)` directly, which is the testable entry point).
- [ ] Lint with `./lint.sh qml/Config.qml qml/minimal/*.qml`. Commit.

### Task 4: Scene skeleton: Backdrop, IconRail, SidePanel, WallGrid
**Files:** Create Backdrop.qml, RailButton.qml, IconRail.qml, SidePanel.qml, WallGrid.qml, MinimalScene.qml.

**Interfaces:**
- `MinimalScene` properties: `colors`, `service` (WallpaperSelectorService), `whService`, `swService`, `cfg` (Config.minimalUi),
  `previewMode: bool`. Signals: `applyRequested(var item, bool pickMonitors)`, `closeRequested()`. Its root Item has
  focus and handles keys: arrows/Home/End/PgUp/PgDn → `gridNav`; Return → apply the selected item; Escape → close the open panel or sheet, else `closeRequested()`.
- `Backdrop.source(url)`: two Images A/B, the new one fades in over 250ms. Statics use the full path with
  sourceSize = the scene size. Video/WE use the thumb. A tint Rectangle (surface colour, 0.25 opacity) sits on top.
- `IconRail` model = `railItems(cfg.rail)`, with `activeId` and the signal `triggered(string id, string kind)`. Width 64. Frosted
  (surfaceContainer at 0.72 + 1px outline at 0.25), radius 18, margins 16, centred vertically, height fits its content.
- `SidePanel`: `open: bool`, `title`, a default content slot, width 320. x slides from rail.right-320 to rail.right+12 (OutCubic 260ms) with an opacity fade.
- `WallGrid`: GridView with model service.filteredModel, cellWidth = width / columns, cellHeight = cellWidth * 9/16 + 4.
  Properties `currentIndex` and `currentKey`. Signals `activated(item)`, `contextRequested(item, x, y)`, `selectionChanged(item)`.
  Fade: wrap it in an Item with `layer.enabled` and a MultiEffect `maskSource` gradient (transparent → opaque over the first and last 64px).
  Delegate: radius-12 clipped thumbnail, a primary ring of 2px when selected (3px plus a glow when it's the current wallpaper),
  a small VID/WE pill and a favourite heart. Hover sets the selection. Wheel scrolls smoothly.
- The grid's left edge = rail.right + 24 + (panel open ? 332 : 0) with an animated margin. The grid is centred in the remaining space,
  max width min(available, columns*360).
- [ ] Build the files, then add `tests/preview` (Task 5) to see the result.

### Task 5: Offscreen preview harness
**Files:** Create `tests/preview/shell.qml` and `tests/preview/run.sh`.
- run.sh: `QT_QPA_PLATFORM=offscreen SKWD_MINIMAL_PREVIEW_OUT=<png> qs -p tests/preview` with the real XDG_RUNTIME_DIR (to reach the daemon socket),
  `SKWD_WALL_INSTALL=<repo>`, and an optional `SKWD_MINIMAL_PREVIEW_STATE=filter|audio|wallhaven|steam|settings|effects|menu` to open a panel.
- shell.qml: a FloatingWindow 2560x1440 containing MinimalScene (previewMode true, apply disabled). When the model is filled
  (or after a 4s timeout), `grabToImage` saves the PNG and the process quits.
- [ ] Run it and Read the PNG. Iterate on the visuals until it looks right. Commit Tasks 4 and 5 together.

### Task 6: Panels, sheets, actions, context menu
**Files:** Create FilterPanel.qml, AudioPanel.qml, Sheet.qml, ThumbMenu.qml. Modify MinimalScene.qml.
- FilterPanel: section labels; a type segmented control (All/PIC/VID/WE → `service.selectedTypeFilter`); a sort list (the same 6 modes →
  `service.sortMode` + `updateFilteredModel()`); a favourites switch (`favouriteFilterActive`); the existing `FolderFilter`; the existing `TagCloud`
  (parentWidth = panel width), with `TagCloud.onCloseRequested` clearing the tags.
- AudioPanel: a mute switch + a 0-100 slider (`Config.saveKey("wallpaperMute"|"wallpaperVolume")` + `DaemonClient.setAudio`).
- Sheet: centred, width min(1400, scene-160), frosted, radius 18. Hosts `WallhavenBrowser`, `SteamWorkshopBrowser`, `SettingsPanel`
  (settingsOpen true) or `EffectsPanel` (selectedPath = the selected item's path), passing the same props the classic selector passes. A click outside or Esc closes it.
- Actions: random runs the FilterBar logic (DaemonClient.randomStart/randomStop, with a brief toast if no types are enabled). lightDark flips `Config.matugenMode`
  and saves it + `DaemonClient.retheme`. The rail button shows a sun or moon.
- ThumbMenu: Favourite toggle (`service.toggleFavourite(name, weId)`), "Apply to monitors…" (→ `applyRequested(item, true)`),
  "Edit tags" (opens the filter panel with the tag search focused). Closes on click outside or Esc.
- The scene owns `MonitorPickerPopup` (anchors.fill, z 1100), opened by MinimalSelector for pickMonitors or per-monitor configs.
- [ ] Preview each state with SKWD_MINIMAL_PREVIEW_STATE and check the PNGs. Commit.

### Task 7: MinimalSelector window + shell switch
**Files:** Create `qml/minimal/MinimalSelector.qml`. Modify `shell.qml` (the loader source is chosen from `Config.selectorUi`), `lint.sh` (add `qml/minimal/*.qml`).
- The API matches WallpaperSelector: `colors` (ignored, it uses its own MatugenColors), `showing`, `selectorService`, `swService`, signals `uiReady`, `wallpaperChanged`.
- Owns WhService/SwService/WallpaperSelectorService (same props as classic) and the `onRequestFilterUpdate → commitFilteredModel()` connection.
  `onShowingChanged(true)` → `service.startCacheCheck()`. `uiReady` fires once the model is populated.
- A PanelWindow on Config.mainMonitor: Overlay layer, Exclusive keyboard focus, anchors all, ExclusionMode.Ignore, namespace
  "skwd-wall-minimal". Opening animation: the scene fades and scales from 0.98 to 1 over 220ms.
- For each other screen (when cfg.coverOtherMonitors): a PanelWindow on the Overlay layer with no keyboard focus showing Backdrop only,
  bound to the same selected item. A click there closes the picker.
- Apply: `_doApply` as in classic (and the monitor picker when per-monitor or Ctrl). `onWallpaperApplied` → `showing = false`
  (the minimal UI always closes on apply, per the spec).
- [ ] `./lint.sh` (no new errors in the minimal files) and `tests/run.sh` PASS. Commit.

### Task 8: Settings toggles for the minimal UI
**Files:** Modify `qml/wallpaper/SettingsPanel.qml` or the settings pages: add a "Minimal UI" section if the settings
pages are data driven; otherwise put the toggles in a new `qml/minimal/MinimalSettings.qml` shown as an extra tab in the Settings sheet.
Toggles: selectorUi (classic/minimal), each rail item, coverOtherMonitors, previewOnSelect, columns. Saved with `Config.saveKey("minimalUi.rail.wallhaven", v)` etc.
- [ ] Preview the settings state. Commit.

### Task 9: Live trial + docs
- [ ] Set `"selectorUi": "minimal"` in ~/.config/skwd-wall/config.json (back it up first, and never print the API keys).
- [ ] Ask the user to press Alt+X. They check that apply works and that skwd-colors.py recolours the desktop.
- [ ] Add a README section to the repo ("Minimal UI (fork)") with the config block and the revert steps. Push `custom` to `fork`.
- [ ] Dotfiles: copy the drop-in into ~/dotfiles (sync.sh), add a STATE.md row and a hyprland-setup-notes.md entry, then run sync.sh, commit and push.
