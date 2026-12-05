import QtQuick

// Mouse wheel / touchpad for the one-row views: fill the view with it (on top; it only
// takes wheel events, clicks and hover go through) and handle `step(n)`, n cards to move
// (negative = back). Both axes count: a WheelHandler only sees its own `orientation`,
// so there is one per axis. Hi-res wheels and touchpads add up to whole notches.
Item {
  id: rw

  property real pixelsPerStep: 90          // touchpad travel for one card
  signal step(int n)

  property real _acc: 0
  function _feed(ev, horizontal) {
    const px = horizontal ? ev.pixelDelta.x : ev.pixelDelta.y
    const ang = horizontal ? ev.angleDelta.x : ev.angleDelta.y
    // Wayland gives mouse wheels a small pixelDelta too (~15 px a notch): only a touchpad's
    // pixels count as travel, everything else goes by notches (120 = one card)
    const touch = ev.device && ev.device.type === PointerDevice.TouchPad && px !== 0
    console.debug("RowWheel", horizontal ? "h" : "v", "angle", ang, "px", px, "touch", touch)
    // wheel down / swipe right-to-left moves forward
    _acc += touch ? -px / pixelsPerStep : -ang / 120
    const n = _acc > 0 ? Math.floor(_acc) : Math.ceil(_acc)
    if (n !== 0) { _acc -= n; step(n) }
  }

  WheelHandler {
    orientation: Qt.Vertical
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(ev) { rw._feed(ev, false) }
  }
  WheelHandler {
    orientation: Qt.Horizontal
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(ev) { rw._feed(ev, true) }
  }
}
