import QtQuick
import Quickshell.Io
import ".."
import "MinimalLogic.js" as L

// Same colour property names as qml/Colors.qml, so the existing panels accept it as `colors`,
// but filled from the user's matugen palette (by default the one the Quickshell lock screen
// and overview read). Keys missing from the file keep the derived defaults below.
QtObject {
  id: c

  property string filePath: Config.resolvePath(Config.minimalUi.colorsFile)

  property var _file: FileView {
    path: c.filePath
    watchChanges: true
    onFileChanged: reload()
    onLoaded: c.applyText(text())
  }

  function applyText(text) {
    var t = (text || "").trim()
    if (!t) return
    try { applyMap(L.mapMatugen(JSON.parse(t))) }
    catch (e) { console.warn("MatugenColors: bad colors file " + filePath + ": " + e) }
  }

  function applyMap(m) {
    for (var k in m)
      if (c.hasOwnProperty(k)) c[k] = m[k]
  }

  // Base palette (fallbacks = the lock screen palette at time of writing)
  property color primary: "#9499b2"
  property color primaryText: "#181e32"
  property color primaryContainer: "#33394f"
  property color primaryContainerText: Qt.lighter(primary, 1.35)
  property color primaryForeground: primaryText
  property color secondary: "#9899a5"
  property color secondaryText: primaryText
  property color secondaryContainer: Qt.darker(secondary, 2.2)
  property color secondaryContainerText: Qt.lighter(secondary, 1.3)
  property color tertiary: "#ab9872"
  property color tertiaryText: "#1f1a10"
  property color tertiaryContainer: Qt.darker(tertiary, 2.2)
  property color tertiaryContainerText: Qt.lighter(tertiary, 1.3)
  property color surface: "#131315"
  property color surfaceText: "#c2bfc1"
  property color surfaceVariant: surfaceContainerHigh
  property color surfaceVariantText: "#9a99a1"
  property color surfaceContainer: "#201f21"
  property color surfaceContainerHigh: "#2a2a2b"
  property color background: surface
  property color backgroundText: surfaceText
  property color error: "#ff6a5d"
  property color errorText: "#3b0906"
  property color errorContainer: Qt.darker(error, 2.4)
  property color errorContainerText: Qt.lighter(error, 1.3)
  property color outline: "#77777e"
  property color shadow: "#000000"
  property color inverseSurface: surfaceText
  property color inverseSurfaceText: surface
  property color inversePrimary: primaryContainer

  // Shared look for the minimal UI
  readonly property string font: Config.minimalUi.font || "Adwaita Sans"   // minimalUi.font in config.json
  readonly property string iconFont: "Symbols Nerd Font"
  readonly property int radiusThumb: 12
  readonly property int radiusPanel: 18
  function alpha(col, a) { return Qt.rgba(col.r, col.g, col.b, a) }
}
