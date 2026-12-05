pragma ComponentBehavior: Bound
import QtQuick

// Right-click menu for a grid item.
Item {
  id: menu

  property var colors
  property var item: null
  property bool isFavourite: false
  property bool open: false
  // Delete needs a second click: the first one arms it and relabels the row.
  property bool confirmDelete: false
  signal chosen(string action)

  function popup(it, fav, px, py) {
    item = it
    isFavourite = fav
    confirmDelete = false
    box.x = Math.min(px, width - box.width - 8)
    box.y = Math.min(py, height - box.height - 8)
    open = true
  }
  function close() { open = false; confirmDelete = false }

  readonly property var _entries: {
    var e = [
      { a: "apply", t: "Apply", i: "\u{f012c}" },
      { a: "monitors", t: "Apply to monitors…", i: "\u{f0379}" },
      { a: "favourite", t: isFavourite ? "Remove favourite" : "Add to favourites", i: isFavourite ? "\u{f02d5}" : "\u{f02d1}" },
      { a: "effects", t: "Effects…", i: "\u{f0a0e}" }
    ]
    if (item && item.type === "we") e.push({ a: "steam", t: "Open Steam page", i: "\u{f04d3}" })
    e.push(confirmDelete
      ? { a: "delete", t: "Click again to move to Trash", i: "\u{f0a7a}", danger: true }
      : { a: "delete", t: "Delete…", i: "\u{f0a7a}", danger: true })
    return e
  }

  visible: open
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: menu.close()
    onWheel: function(w) { menu.close(); w.accepted = false }
  }

  Rectangle {
    id: box
    width: 230
    height: col.implicitHeight + 12
    radius: 14
    color: menu.colors ? menu.colors.alpha(menu.colors.surfaceContainerHigh, 0.97) : "#f02a2a2b"
    border.width: 1
    border.color: menu.colors ? menu.colors.alpha(menu.colors.outline, 0.3) : "#40777777"
    MouseArea { anchors.fill: parent }

    Column {
      id: col
      anchors.left: parent.left; anchors.right: parent.right
      anchors.top: parent.top; anchors.margins: 6
      Repeater {
        model: menu._entries
        Rectangle {
          id: entry
          required property var modelData
          width: col.width; height: 34; radius: 9
          readonly property bool danger: entry.modelData.danger === true
          readonly property color accent: danger
            ? (menu.colors && menu.colors.error !== undefined ? menu.colors.error : "#e06c75")
            : (menu.colors ? menu.colors.primary : "#9499b2")
          color: (rowHover.hovered || (danger && menu.confirmDelete)) && menu.colors
            ? menu.colors.alpha(entry.accent, danger && menu.confirmDelete ? 0.24 : 0.16) : "transparent"
          Row {
            anchors.left: parent.left; anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
              width: 18
              text: entry.modelData.i
              font.family: menu.colors ? menu.colors.iconFont : "Symbols Nerd Font"
              font.pixelSize: 15
              color: entry.accent
            }
            Text {
              text: entry.modelData.t
              font.family: menu.colors ? menu.colors.font : "monospace"
              font.pixelSize: 12
              color: entry.danger ? entry.accent : (menu.colors ? menu.colors.surfaceText : "#ddd")
            }
          }
          HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
          TapHandler {
            onTapped: {
              if (entry.modelData.a === "delete" && !menu.confirmDelete) { menu.confirmDelete = true; return }
              var it = menu.item
              menu.close()
              menu.item = it
              menu.chosen(entry.modelData.a)
            }
          }
        }
      }
    }
  }
}
