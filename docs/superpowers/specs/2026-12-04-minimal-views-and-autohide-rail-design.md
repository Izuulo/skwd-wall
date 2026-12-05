# Minimal picker: switchable views and an auto-hiding rail

## Views

`minimalUi.view` picks the layout: `grid` (default), `coverflow`, `filmstrip`, `slices`, `hex`.
It is normalized in `MinimalLogic.js` (unknown values fall back to `grid`) and chosen with
the "View" chips at the top of the Settings panel. The change applies live.

Each view is one QML file whose root is `WallView` (`qml/minimal/WallView.qml`), which
documents the interface. `MinimalScene` loads the file named by `L.viewFile(view)` in a
Loader, hands it `host: scene`, and only uses the interface:

- `currentIndex` (read/write), `currentItem`, `count`
- `implicitWidth`/`implicitHeight` within `host.viewAvailWidth/Height`
- `framed`: whether the frosted card is drawn behind it
- `navHint`: extra text for the key-hint line
- `positionAt(i)`, `navigate(key)`
- `activated(item, pickMonitors)`, `contextRequested(item, x, y)`

The selection is kept when switching views. Shared pieces: `ThumbBadges` (type pill,
favourite heart, applied tick) and WallView's `hoverSelect` (waits for real mouse movement
after keyboard navigation) and `click` (left applies, ctrl picks monitors, right opens
the menu).

| View | Layout | Keys |
|---|---|---|
| Grid | the existing fading grid | `gridNav` |
| Coverflow | tilted cards in one row, selected centred and largest, blurred copy behind; no card | `rowNav` |
| Filmstrip | one row of large flat 16:9 cards, selection centred | `rowNav` |
| Slices | tall skewed strips, the selected one widens; no card, straight on the wallpaper | `rowNav` |
| Hex | honeycomb with offset rows | `gridNav` (same column index is the honeycomb neighbour) |

`rowNav`: every arrow steps one card, page keys jump five. On the one-row views the mouse
wheel (either axis, touchpads accumulate) steps one card per notch.

Filmstrip and Slices soften their ends with `EdgeFade` (a layer effect): towards each side
the strip goes out of focus, then fades to transparent. Note for MultiEffect gradient masks:
`maskThresholdMin: 0.5, maskSpreadAtMin: 1.0` gives a smooth ramp; `0.0 / 1.0` shows
everything (the earlier fade masks did nothing; Grid, Hex and the Steam/Wallhaven
sheets now use 0.5 too).

## Search and filters bar

`ViewFilterBar` sits under every view, above the key hints (inside the card when the view
is framed, on its own frosted pill when not): search field, type chips, 12 hue dots + mono,
favourites, and Reset while anything is on. `/` or Ctrl+F focuses the search; Return, Esc
(on an empty field) or ↑/↓ hand the keys back to the view. The Filter side panel still has
sort, folders and tags.

## Auto-hiding rail

`minimalUi.rail.autoHide` (default off; "Auto-hide" chip next to the rail side). The rail
slides past its screen edge and the view uses the freed space. A 6 px hover strip on that
edge brings it back. It stays while the cursor is on the rail or a panel/sheet is open
(including panels opened from the keyboard, like `/`), and hides 400 ms after that ends.
Works for both sides. `rail.side` is now actually honoured (it was always `left`).

## Testing

Unit tests in `tests/qs` (config normalization, `rowNav`, `viewFile`), offscreen
screenshots with `SKWD_PREVIEW_VIEW=<view> [SKWD_PREVIEW_AUTOHIDE=1] tests/preview/run.sh`,
lint must not add warnings, then a live check on the GPU path (masks and blur are off
in the offscreen software renderer).

## Wait for the transition

`minimalUi.waitForTransition` (default off; "Wait for transition" chip under Behaviour,
shown while "Hide windows" is on). After an apply that went to wallfx
(`DaemonClient.lastApplyFx`), the picker fades out but the windows stay on their hidden
workspaces until the transition has played. wallfx reports progress in
`$XDG_RUNTIME_DIR/skwd-wallfx.state` (one word): the helper writes `preparing`, then
`skip` if it fell back to a plain apply; the fx instance writes its phase (`loading`,
`run`, `held`, `fadeout`, `idle`). The picker restores on `idle` after a phase, or on
`skip`. If nothing is written within 3 s (wallfx not running) it restores, and it caps
the wait at 25 s (a first cut-out can take 20 s). Any click or key during the wait
restores at once. The preview steps aside once the transition is on screen.
