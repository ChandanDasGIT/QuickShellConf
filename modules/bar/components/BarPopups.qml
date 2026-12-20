pragma Singleton
import QtQuick
import Quickshell

// Only one bar popup open at a time: each popup announces itself when it opens and
// closes itself when another one does, or when the bar is pressed outside its own button.
Singleton {
    // Set by Bar.qml; popups add it to their focus grab so presses on the bar reach the bar.
    property var barWindow: null

    signal opened(string name)
    // A press anywhere on the bar, in bar window coordinates.
    signal barPressed(point pos)

    function inside(item, pos) {
        return item !== null && item !== undefined && item.contains(item.mapFromItem(null, pos.x, pos.y));
    }
}
