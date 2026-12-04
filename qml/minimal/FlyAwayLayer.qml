pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Frozen copies of the visible windows, drawn exactly over the real ones, that fly off
// screen while the windows are hidden (HyprWindowHider) and fly back in before restore.
//
//   capture()  -> grabs every window on each monitor's active workspace; emits captured()
//                 once all copies have a frame (or after a short timeout)
//   away       -> true: copies fly out from the screen centre; false: they fly back in
//
// The layer takes no input (empty mask) and sits on the Top layer, under the picker.
Scope {
  id: fly

  property bool enabled: true
  property bool away: false
  property bool shown: false              // map the layers (true from capture() until reset())
  readonly property int duration: 460
  signal captured()

  // { "DP-3": [ { addr, x, y, w, h, z, toplevel } ] }
  property var perScreen: ({})
  property int _pending: 0
  property bool _emitted: false

  function _strip(a) { return String(a || "").replace(/^0x/, "").toLowerCase() }

  function capture() {
    _emitted = false
    if (!enabled) { _emit(); return }
    Hyprland.refreshToplevels()
    infoProc.running = true
    timeout.restart()
  }

  function reset() { shown = false; away = false; perScreen = ({}) }

  function _emit() {
    if (_emitted) return
    _emitted = true
    timeout.stop()
    fly.captured()
  }

  function _frameReady() {
    _pending = Math.max(0, _pending - 1)
    if (_pending === 0) _emit()
  }

  Timer { id: timeout; interval: 350; onTriggered: fly._emit() }

  Process {
    id: infoProc
    command: ["sh", "-c", "hyprctl -j monitors; printf '\\n#SKWD#\\n'; hyprctl -j clients"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parts = text.split("#SKWD#")
        var mons = [], clients = []
        try { mons = JSON.parse(parts[0]); clients = JSON.parse(parts[1]) } catch (e) { fly._emit(); return }
        var tops = Hyprland.toplevels.values
        var byAddr = {}
        for (var i = 0; i < tops.length; i++) byAddr[fly._strip(tops[i].address)] = tops[i]

        var out = {}, count = 0
        for (var m = 0; m < mons.length; m++) {
          var mon = mons[m]
          var ws = mon.activeWorkspace ? mon.activeWorkspace.id : null
          var list = []
          for (var c = 0; c < clients.length; c++) {
            var cl = clients[c]
            if (!cl.mapped || cl.hidden || !cl.workspace || cl.workspace.id !== ws) continue
            var tl = byAddr[fly._strip(cl.address)]
            if (!tl || !tl.wayland) continue
            list.push({
              addr: cl.address,
              x: cl.at[0] - mon.x, y: cl.at[1] - mon.y,
              w: cl.size[0], h: cl.size[1],
              // most recently focused on top, floating above tiled
              z: (cl.floating ? 1000 : 0) + (500 - (cl.focusHistoryID ?? 0)),
              toplevel: tl.wayland
            })
          }
          count += list.length
          out[mon.name] = list
        }
        fly._pending = count
        fly.perScreen = out
        fly.shown = true
        if (count === 0) fly._emit()
      }
    }
  }

  Variants {
    model: fly.shown ? Quickshell.screens : []   // no surfaces until there is something to draw
    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      readonly property var wins: fly.perScreen[modelData.name] || []
      visible: fly.shown && wins.length > 0
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.namespace: "skwd-wall-minimal-fly"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Repeater {
        model: win.wins
        ScreencopyView {
          id: copy
          required property var modelData
          required property int index
          captureSource: modelData.toplevel
          live: false
          z: modelData.z
          width: modelData.w
          height: modelData.h

          // flight path: straight out from the screen centre, far enough to leave the screen
          readonly property real cx: modelData.x + modelData.w / 2 - win.width / 2
          readonly property real cy: modelData.y + modelData.h / 2 - win.height / 2
          readonly property real len: Math.max(1, Math.sqrt(cx * cx + cy * cy))
          readonly property real dist: Math.max(win.width, win.height) * 0.9
          readonly property real dx: (len < 40 ? 0 : cx / len) * dist
          readonly property real dy: (len < 40 ? 1 : cy / len) * dist   // centred windows drop down

          property real t: 0
          x: modelData.x + dx * t
          y: modelData.y + dy * t
          scale: 1 - 0.18 * t
          opacity: 1 - 0.85 * t
          rotation: (cx >= 0 ? 1 : -1) * 4 * t

          property bool _counted: false
          onHasContentChanged: if (hasContent && !_counted) { _counted = true; fly._frameReady() }

          states: State { name: "away"; when: fly.away; PropertyChanges { copy.t: 1 } }
          transitions: [
            Transition {
              to: "away"
              SequentialAnimation {
                PauseAnimation { duration: Math.min(copy.index, 6) * 28 }
                NumberAnimation { property: "t"; duration: fly.duration; easing.type: Easing.InCubic }
              }
            },
            Transition {
              from: "away"
              SequentialAnimation {
                PauseAnimation { duration: Math.min(copy.index, 6) * 20 }
                NumberAnimation { property: "t"; duration: fly.duration - 80; easing.type: Easing.OutCubic }
              }
            }
          ]
        }
      }
    }
  }
}
