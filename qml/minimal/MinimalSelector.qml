pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import QtQuick
import ".."
import "../services"
import "../wallpaper"

// Minimal picker. Same outward API as wallpaper/WallpaperSelector.qml so shell.qml can
// load either: colors, showing, selectorService, swService, wallpaperChanged(), uiReady().
Scope {
  id: sel

  property var colors                        // classic palette (unused; we follow matugen)
  property bool showing: false
  property alias selectorService: svc
  property alias swService: sw
  property alias _whService: wh
  property string mainMonitor: Config.mainMonitor
  readonly property var cfg: Config.minimalUi
  signal wallpaperChanged()
  signal uiReady()

  MatugenColors {
    id: mc
    filePath: Config.resolvePath(sel.cfg.colorsFile)
  }

  WallhavenService {
    id: wh
    wallpaperDir: Config.wallpaperDir
    apiKey: Config.wallhavenApiKey
  }
  SteamWorkshopService {
    id: sw
    weDir: Config.weDir
    apiKey: Config.steamApiKey
  }
  WallpaperSelectorService {
    id: svc
    scriptsDir: Config.scriptsDir
    homeDir: Config.homeDir
    wallpaperDir: Config.wallpaperDir
    videoDir: Config.videoDir
    cacheBaseDir: Config.cacheDir
    weDir: Config.weDir
    weAssetsDir: Config.weAssetsDir
    showing: sel.showing
    onRequestFilterUpdate: commitFilteredModel()
    onModelUpdated: if (!sel._ready) { sel._ready = true; sel.uiReady() }
    onWallpaperApplied: {
      sel.wallpaperChanged()
      sel.requestClose()
    }
  }
  property bool _ready: false

  // ── open / close choreography (Hyprland) ──
  // open:  capture window copies -> hide windows instantly -> copies fly out, picker fades in
  // close: picker fades out, copies fly back -> restore windows instantly -> quit
  property bool _hideNow: false    // HyprWindowHider active
  property bool _uiIn: false       // picker faded in
  property bool _closing: false
  readonly property bool _flyMode: sel.cfg.hideWindows && hider.available

  HyprWindowHider {
    id: hider
    active: sel.showing && sel._hideNow && sel.cfg.hideWindows
  }
  FlyAwayLayer {
    id: fly
    enabled: sel._flyMode
    onCaptured: {
      sel._hideNow = true
      sel._uiIn = true
      Qt.callLater(function() { fly.away = true })
    }
  }
  // without Hyprland, fall back to covering the screens with the wallpaper
  readonly property bool coverMode: sel.cfg.hideWindows && !hider.available

  function _open() {
    _closing = false
    closeTimer.stop(); quitTimer.stop()
    if (_flyMode) fly.capture()
    else _uiIn = true
  }

  function requestClose() {
    if (!showing || _closing) return
    _closing = true
    _uiIn = false
    fly.away = false
    closeTimer.interval = fly.shown ? fly.duration + 40 : 150
    closeTimer.restart()
  }

  Timer {
    id: closeTimer
    onTriggered: { sel._hideNow = false; quitTimer.restart() }   // restore runs with animations off
  }
  Timer {
    id: quitTimer
    interval: 60
    onTriggered: { sel.showing = false }
  }

  onShowingChanged: {
    if (showing) { svc.startCacheCheck(); _open() }
    else { _uiIn = false; _hideNow = false; _closing = false; fly.reset() }
  }
  Component.onCompleted: if (showing) { svc.startCacheCheck(); _open() }

  // ── main screen: wallpaper preview on the Bottom layer, so it fills the whole screen and
  //    bars (Top layer) stay drawn over it; the windows are hidden so nothing sits between ──
  PanelWindow {
    id: previewWin
    screen: mainWin.screen
    anchors { top: true; bottom: true; left: true; right: true }
    visible: sel.showing && !sel.coverMode
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "skwd-wall-minimal-preview"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Backdrop {
      anchors.fill: parent
      colors: mc
      item: scene.backdropItem
      solid: false
      tint: 0
      opacity: (sel._uiIn && scene.previewDiffers) ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
  }

  // ── main screen: the picker ──
  PanelWindow {
    id: mainWin
    screen: Quickshell.screens.find(s => s.name === sel.mainMonitor) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    visible: sel.showing
    color: "transparent"
    // respect bars' exclusive zones (waybar etc. stay visible above the picker)
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.namespace: "skwd-wall-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: sel.showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MinimalScene {
      id: scene
      anchors.fill: parent
      colors: mc
      service: svc
      whService: wh
      swService: sw
      cfg: sel.cfg
      coverMode: sel.coverMode
      externalBackdrop: !sel.coverMode
      // fades in towards the middle of the screen (no spring, no overshoot)
      opacity: sel._uiIn ? 1 : 0
      scale: sel._uiIn ? 1 : 0.94
      transformOrigin: Item.Center
      Behavior on opacity { NumberAnimation { duration: sel._uiIn ? 220 : 150; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: sel._uiIn ? 260 : 150; easing.type: sel._uiIn ? Easing.OutQuart : Easing.InCubic } }
      onCloseRequested: sel.requestClose()
      Component.onCompleted: forceActiveFocus()
    }
  }

  // ── other screens (non-Hyprland only): hide the windows behind a tinted copy of the preview ──
  Variants {
    model: sel.coverMode
      ? Quickshell.screens.filter(s => s.name !== (mainWin.screen ? mainWin.screen.name : ""))
      : []
    PanelWindow {
      required property var modelData
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      visible: sel.showing
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "skwd-wall-minimal-cover"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Backdrop {
        anchors.fill: parent
        colors: mc
        item: scene.backdropItem
        tint: 0.4
        opacity: sel.showing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
      }
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: sel.requestClose()
      }
    }
  }
}
