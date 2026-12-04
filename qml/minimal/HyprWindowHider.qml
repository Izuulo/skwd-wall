import QtQuick
import Quickshell
import Quickshell.Io

// Hides every window while the picker is open by switching each monitor to an empty
// workspace (with Hyprland's animations briefly off, so the switch is instant; FlyAwayLayer
// animates copies of the windows instead), then switches each monitor back on close.
//
// The daemon SIGKILLs the UI when the toggle key is pressed again, so QML cannot be relied
// on to restore. A detached watcher waits for this quickshell process to exit and runs the
// same restore. Restore is idempotent: a monitor is only switched back if it is still on the
// temporary workspace, so the early restore (on close) and the watcher never fight.
//
// Hidden workspaces are ids >= 91, above the linked 1..10 pairs, so workspace linking
// scripts that only react to 1..10 stay quiet. The focused monitor is hidden first and
// restored last for the same reason.
Item {
  id: hider

  property bool active: false
  readonly property bool available: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== null
                                    && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""

  property string _qsPid: ""
  property string _restoreLua: ""
  property bool _hidden: false

  // Workspace switches run with animations off (no slide, no spring shake); the previous
  // value is put back by a oneshot timer once the switch has happened. skwd_anim is a
  // global so a quick hide+restore does not save "off" as the original value.
  readonly property string _animOff:
      'if skwd_anim == nil then skwd_anim = hl.get_config("animations.enabled") end '
    + 'hl.config({ animations = { enabled = false } }) '
  readonly property string _animBack:
      'hl.timer(function() if skwd_anim ~= nil then hl.config({ animations = { enabled = skwd_anim } }) skwd_anim = nil end end, '
    + '{ timeout = 120, type = "oneshot" }) '

  readonly property string _hideLua:
      _animOff
    + 'local used = {} '
    + 'for _, w in ipairs(hl.get_workspaces()) do if w.id then used[w.id] = true end end '   // special workspaces have no id
    + 'local act = hl.get_active_monitor() '
    + 'local mons = {} '
    + 'for _, m in ipairs(hl.get_monitors()) do '
    + '  if act and m.name == act.name then table.insert(mons, 1, m) else mons[#mons + 1] = m end '
    + 'end '
    + 'local id, out = 91, {} '
    + 'for _, m in ipairs(mons) do '
    + '  local cur = m.active_workspace and m.active_workspace.id '
    + '  if cur and cur > 0 then '
    + '    while used[id] do id = id + 1 end '
    + '    used[id] = true '
    + '    out[#out + 1] = m.name .. "=" .. cur .. "=" .. id '
    + '    m:set_workspace(id) '
    + '  end '
    + 'end '
    + _animBack
    + 'return table.concat(out, " ")'

  // "DP-3=1=91 DP-1=6=92" (focused first) -> Lua that restores in reverse order
  function _buildRestore(spec) {
    var parts = spec.trim().split(/\s+/).filter(function(s) { return /^[^=\s"]+=\d+=\d+$/.test(s) })
    if (parts.length === 0) return ""
    var lua = _animOff
    for (var i = parts.length - 1; i >= 0; i--) {
      var p = parts[i].split("=")
      lua += 'do local m = hl.get_monitor("' + p[0] + '") '
           + 'if m and m.active_workspace and m.active_workspace.id == ' + p[2]
           + ' then m:set_workspace(' + p[1] + ') end end '
    }
    return lua + _animBack
  }

  function hide() {
    if (!available || _hidden || hideProc.running) return
    if (_qsPid === "") return            // pidProc calls hide() again once it knows the pid
    hideProc.running = true
  }

  // emitted once Hyprland has switched the monitors back (or right away if nothing was hidden)
  signal restored()

  function restore() {
    if (!_hidden || _restoreLua === "") { _hidden = false; restored(); return }
    _hidden = false
    restoreProc.running = true
  }

  onActiveChanged: active ? hide() : restore()
  Component.onCompleted: if (available) pidProc.running = true

  Process {
    id: pidProc
    command: ["sh", "-c", "echo $PPID"]
    stdout: StdioCollector { onStreamFinished: { hider._qsPid = text.trim(); if (hider.active) hider.hide() } }
  }

  Process {
    id: restoreProc
    command: ["hyprctl", "repl", hider._restoreLua]
    onExited: hider.restored()
  }

  Process {
    id: hideProc
    command: ["hyprctl", "repl", hider._hideLua]
    stdout: StdioCollector {
      onStreamFinished: {
        var lua = hider._buildRestore(text)
        if (lua === "") { console.warn("HyprWindowHider: hide returned", JSON.stringify(text)); return }
        hider._restoreLua = lua
        hider._hidden = true
        if (/^\d+$/.test(hider._qsPid)) {
          Quickshell.execDetached(["sh", "-c",
            'tail --pid="$1" -s 0.2 -f /dev/null 2>/dev/null; hyprctl repl "$2" >/dev/null 2>&1',
            "skwd-wall-restore", hider._qsPid, lua])
        }
        // closed again before hyprctl answered
        if (!hider.active) hider.restore()
      }
    }
  }
}
