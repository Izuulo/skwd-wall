# Minimal UI for skwd-wall (v1 fork, branch `custom`)

Date: 2026-12-04. Status: design approved, not built yet.

## Goal
A minimal wallpaper picker that feels like a native wallpaper switcher. Your windows disappear behind
a full-screen backdrop, a slim icon rail on the left opens feature panels, and a scrollable grid in
the middle fades out at the top and bottom. Every part of the UI can be switched on or off in the config.
It matches the user's Quickshell overview and lock screen.

## Approach
A new frontend in `qml/minimal/`, built next to the existing one and reusing the existing services
(`WallpaperSelectorService`, `WallhavenService`, `SteamWorkshopService`, `DaemonClient`) and the existing
feature panels where they fit. `shell.qml` loads the classic or the minimal selector according to
`selectorUi` in `~/.config/skwd-wall/config.json` (`"classic"` default, `"minimal"` opt-in).
Upstream files change as little as possible, so the `custom` branch rebases cleanly onto `origin/v1`.

Rejected: rewriting `WallpaperSelector.qml` in place (constant rebase conflicts) and a standalone
socket-only picker (would mean reimplementing Wallhaven, Steam, effects and settings).

## Plumbing
- The systemd user drop-in `~/.config/systemd/user/skwd-daemon.service.d/override.conf` sets
  `SKWD_WALL_INSTALL=%h/Documents/projects/skwd-wall`, so the daemon spawns
  `quickshell -p <clone>/shell.qml`.
- To revert: delete the drop-in, run `systemctl --user daemon-reload`, then `systemctl --user restart skwd-daemon`.
- Applying still goes through `service.applyStatic/applyVideo/applyWE`, so the daemon's
  `skwd.wall.applied` event (used by `~/.config/hypr/scripts/skwd-colors.py`) is unchanged.

## Window and backdrop
- A full-screen Overlay layer-shell window on `Config.mainMonitor` (DP-3) with exclusive keyboard focus.
- When `coverOtherMonitors` is on, each other monitor gets a plain cover window that takes no input and shows the backdrop.
- The backdrop is the selected wallpaper, crossfading on selection change. Video and WE items show their
  thumbnail or preview image, never a playing video. A dark tint sits over it for legibility.

## Rail (left)
- A narrow frosted vertical rail. From the top: Library/filter (search, sort, type, favourites, folder, tags),
  Wallhaven, Steam Workshop, Random (instant action), Light/Dark (instant toggle), Effects, Audio.
  Settings is pinned at the bottom.
- Clicking an icon slides its panel out beside the rail and the grid shifts right. The same icon or Esc closes it.
- Panels reuse the existing components (SettingsPanel, EffectsPanel, WallhavenBrowser,
  SteamWorkshopBrowser, TagCloud, audio controls), restyled for a tall narrow panel. A component that can't fit
  opens as a larger centred sheet instead.

## Grid
- Vertical scrolling, 16:9 thumbnails from the existing thumbnail cache, with the top and bottom edges faded
  by an opacity-mask gradient.
- Hover or the arrow keys select a thumbnail, and the backdrop previews it. Click or Enter applies and closes.
  Esc closes without applying.
- Right-click opens a context menu: favourite, edit tags, apply to one monitor (the existing MonitorPickerPopup).
- A type badge marks video and WE items. The current wallpaper gets a primary-colour ring.

## Look
- Colours come from `~/.config/quickshell/lockscreen/colors.json` (matugen; keys such as primary, surface,
  surface_container, surface_container_high, on_surface, on_surface_variant, outline, tertiary, error).
  The file is watched, with fallbacks if it is missing.
- JetBrainsMono Nerd Font, 12px radius on thumbnails and 18px on panels, translucent `surface_container` panels with blur.

## Config (`minimalUi` block)
```json
"selectorUi": "minimal",
"minimalUi": {
  "rail": { "side": "left", "filter": true, "wallhaven": true, "steam": true,
            "random": true, "lightDark": true, "effects": true, "audio": true },
  "coverOtherMonitors": true,
  "previewOnSelect": true,
  "grid": { "columns": 5, "thumbHeight": 180 }
}
```
Read in `Config.qml`, and also exposed as switches in the Settings panel.

## Testing
- Load and render with `qs -p` on a silent workspace or a no-focus window, captured with `grim -o DP-3`.
  Never open focus-stealing UI without telling the user first.
- `lint.sh` and the existing tests.
- Final check: the user opens it with Alt+X, applies a wallpaper, and matugen recolours via `skwd-colors.py`.
