pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"

// Scrollable wallpaper grid whose top and bottom edges fade out.
// Selection follows hover and the keyboard; the scene owns apply/close.
Item {
  id: wg

  property var colors
  property var model
  property var service              // for favourite lookups
  property int columns: 5
  property string currentPath: ""   // applied wallpaper (gets a ring)
  property string currentWeId: ""
  property real fade: 72            // px of fade at top and bottom
  property alias currentIndex: grid.currentIndex
  readonly property var currentItem: (grid.currentIndex >= 0 && model && grid.currentIndex < model.count)
    ? model.get(grid.currentIndex) : null
  readonly property int count: grid.count
  // shader masks need a GPU scene graph; the software renderer (offscreen preview) gets plain images
  readonly property bool fx: GraphicsInfo.api !== GraphicsInfo.Software

  signal activated(var item, bool pickMonitors)
  signal contextRequested(var item, real x, real y)

  // Keyboard moved the selection: scroll just enough that its row sits clear of the
  // faded edges. Works from the running animation's target so held keys don't stutter.
  // While true, hover only re-selects after the mouse really moves (the grid scrolling
  // under a still cursor must not steal the selection).
  property bool keyboardNav: false
  property real _mx: -1
  property real _my: -1
  function ensureVisible(idx) {
    if (idx < 0) return
    keyboardNav = true
    var row = Math.floor(idx / columns)
    var top = grid.originY + row * grid.cellHeight
    var bottom = top + grid.cellHeight
    var pad = fade * 0.8
    var cur = scrollAnim.running ? scrollAnim.to : grid.contentY
    var target = cur
    if (top - pad < cur) target = top - pad
    else if (bottom + pad > cur + grid.height) target = bottom + pad - grid.height
    target = Math.max(grid._minY, Math.min(grid._maxY, target))
    wheelAnim.stop()
    if (target !== cur) { scrollAnim.to = target; scrollAnim.restart() }
  }
  function _hoverSelect(area, mx, my, idx) {
    var p = area.mapToItem(wg, mx, my)
    var moved = Math.abs(p.x - _mx) + Math.abs(p.y - _my) > 3
    _mx = p.x; _my = p.y
    if (keyboardNav && !moved) return
    keyboardNav = false
    if (grid.currentIndex !== idx && !grid.moving) grid.currentIndex = idx
  }

  function positionAt(idx) {
    if (idx < 0) return
    grid.positionViewAtIndex(idx, GridView.Center)
  }

  Item {
    id: content
    anchors.fill: parent
    layer.enabled: wg.fx
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.0
      maskSpreadAtMin: 1.0
    }

    GridView {
      id: grid
      anchors.fill: parent
      model: wg.model
      cellWidth: Math.floor(width / wg.columns)
      cellHeight: Math.round((cellWidth - 14) * 9 / 16) + 14
      topMargin: wg.fade * 0.6
      bottomMargin: wg.fade * 0.6
      cacheBuffer: cellHeight * 4
      boundsBehavior: Flickable.StopAtBounds
      flickDeceleration: 3000
      maximumFlickVelocity: 12000
      currentIndex: -1
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: false
      clip: false

      NumberAnimation { id: scrollAnim; target: grid; property: "contentY"; duration: 220; easing.type: Easing.OutCubic }

      // Faster wheel than Flickable's default: one notch = two rows, glided; notches that
      // arrive mid-glide add to the target so a quick spin covers many rows.
      // Only real touchpads use pixelDelta (2.5x): on Wayland Qt fills pixelDelta for
      // high-res mouse wheels too, which made mouse scrolling crawl.
      // originY moves when the model changes while scrolled, so both ends follow it
      readonly property real _minY: originY - topMargin
      readonly property real _maxY: Math.max(_minY, contentHeight - height + bottomMargin + originY)
      property real _wheelTarget: 0
      NumberAnimation { id: wheelAnim; target: grid; property: "contentY"; duration: 160; easing.type: Easing.OutQuad }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(ev) {
          var dy
          if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
            wheelAnim.stop()
            grid.contentY = Math.max(grid._minY, Math.min(grid._maxY, grid.contentY - ev.pixelDelta.y * 2.5))
            return
          }
          dy = -ev.angleDelta.y / 120 * grid.cellHeight * 2
          var from = wheelAnim.running ? grid._wheelTarget : grid.contentY
          grid._wheelTarget = Math.max(grid._minY, Math.min(grid._maxY, from + dy))
          scrollAnim.stop()
          wheelAnim.stop()
          wheelAnim.to = grid._wheelTarget
          wheelAnim.start()
        }
      }

      delegate: Item {
        id: cell
        required property int index
        required property var model
        width: grid.cellWidth
        height: grid.cellHeight

        readonly property bool selected: grid.currentIndex === index
        readonly property bool isCurrent: (model.weId && model.weId === wg.currentWeId)
          || (!!model.path && model.path === wg.currentPath)
        readonly property string kind: (model.type === "we") ? "WE"
          : (model.type === "video" || model.videoFile) ? "VID" : ""

        Item {
          id: card
          anchors.fill: parent
          anchors.margins: 7
          scale: cell.selected ? 1.04 : 1.0
          Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          z: cell.selected ? 2 : 1

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: wg.colors ? wg.colors.radiusThumb : 12
            color: wg.colors ? wg.colors.alpha(wg.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
          }

          Image {
            id: img
            anchors.fill: parent
            source: cell.model.thumb ? ImageService.fileUrl(cell.model.thumb) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: 480
            sourceSize.height: 270
            visible: !wg.fx
            layer.enabled: wg.fx
          }
          Rectangle {
            id: imgMask
            anchors.fill: parent
            radius: frame.radius
            visible: false
            layer.enabled: true
          }
          MultiEffect {
            visible: wg.fx
            anchors.fill: parent
            source: img
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // ring: selected = primary, applied = tertiary dashed-ish (thinner, always on)
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: frame.radius + 3
            color: "transparent"
            border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
            border.color: !wg.colors ? "#9499b2"
              : cell.selected ? wg.colors.primary
              : wg.colors.alpha(wg.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          // type pill
          Rectangle {
            visible: cell.kind !== ""
            anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.margins: 8
            width: kindText.implicitWidth + 12; height: 18; radius: 9
            color: wg.colors ? wg.colors.alpha(wg.colors.surface, 0.75) : "#c0131315"
            Text {
              id: kindText
              anchors.centerIn: parent
              text: cell.kind
              font.family: wg.colors ? wg.colors.font : "monospace"
              font.pixelSize: 9
              font.weight: Font.Bold
              color: wg.colors ? wg.colors.primary : "#9499b2"
            }
          }

          // favourite heart
          Text {
            visible: !!wg.service && !!wg.service.favouritesDb
              && wg.service.isFavourite(cell.model.name, cell.model.weId)
            anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 8
            text: "\u{f02d1}"
            font.family: wg.colors ? wg.colors.iconFont : "Symbols Nerd Font"
            font.pixelSize: 14
            color: wg.colors ? wg.colors.primary : "#9499b2"
            style: Text.Raised
            styleColor: "#80000000"
          }

          // applied marker
          Rectangle {
            visible: cell.isCurrent
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 8
            width: 18; height: 18; radius: 9
            color: wg.colors ? wg.colors.tertiary : "#ab9872"
            Text {
              anchors.centerIn: parent
              text: "\u{f012c}"
              font.family: wg.colors ? wg.colors.iconFont : "Symbols Nerd Font"
              font.pixelSize: 11
              color: wg.colors ? wg.colors.surface : "#131315"
            }
          }
        }

        MouseArea {
          id: cellMouse
          anchors.fill: parent
          anchors.margins: 7
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onContainsMouseChanged: if (containsMouse) wg._hoverSelect(cellMouse, cellMouse.mouseX, cellMouse.mouseY, cell.index)
          onPositionChanged: function(mouse) { wg._hoverSelect(cellMouse, mouse.x, mouse.y, cell.index) }
          onClicked: function(mouse) {
            wg.keyboardNav = false
            grid.currentIndex = cell.index
            var it = wg.model.get(cell.index)
            if (mouse.button === Qt.RightButton) {
              var p = mapToItem(wg, mouse.x, mouse.y)
              wg.contextRequested(it, p.x, p.y)
            } else {
              wg.activated(it, !!(mouse.modifiers & Qt.ControlModifier))
            }
          }
        }
      }
    }
  }

  // vertical alpha mask: transparent -> opaque over `fade` px at both ends
  Item {
    id: fadeMask
    anchors.fill: parent
    layer.enabled: true
    visible: false
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: Math.min(0.45, wg.fade / Math.max(1, wg.height)); color: "white" }
        GradientStop { position: Math.max(0.55, 1 - wg.fade / Math.max(1, wg.height)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }

  // Empty state
  Text {
    anchors.centerIn: parent
    visible: grid.count === 0
    text: "No wallpapers match"
    font.family: wg.colors ? wg.colors.font : "monospace"
    font.pixelSize: 14
    color: wg.colors ? wg.colors.alpha(wg.colors.surfaceText, 0.6) : "#999"
  }
}
