import QtQuick
import "../services"

Text {
    font.family: Theme.family
    font.pixelSize: 13
    font.hintingPreference: Font.PreferVerticalHinting
    antialiasing: true
    renderType: Text.NativeRendering
    font.weight: Font.Medium
    color: Theme.ink
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    maximumLineCount: 1
    elide: Text.ElideRight
    Behavior on color { ColorAnimation { duration: 135 } }
}
