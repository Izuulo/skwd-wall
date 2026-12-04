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
      sel.showing = false
    }
  }
  property bool _ready: false

  // Hyprland: slide every window away by switching to empty workspaces (restored on close)
  HyprWindowHider {
    id: hider
    active: sel.showing && sel.cfg.hideWindows
  }
  // without Hyprland, fall back to covering the screens with the wallpaper
  readonly property bool coverMode: sel.cfg.hideWindows && !hider.available

  onShowingChanged: if (showing) svc.startCacheCheck()
  Component.onCompleted: if (showing) svc.startCacheCheck()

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
      opacity: sel.showing ? 1 : 0
      scale: sel.showing ? 1 : 0.985
      Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
      onCloseRequested: sel.showing = false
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
        onClicked: sel.showing = false
      }
    }
  }
}
