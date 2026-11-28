import QtQuick
import "../services"
import "IconGlyphs.js" as Glyphs

Text {
    id: root
    required property string name
    property string materialFamily: Theme.iconFamily
    property color tint: Theme.ink
    property real size: 15
    property bool smoothTransform: false
    readonly property bool isNerd: !!Glyphs.nerd[name]
    readonly property bool isMaterial: name !== "spark" && !isNerd

    width: size
    height: size
    anchors.alignWhenCentered: false
    Accessible.ignored: true

    text: Glyphs.codes[name] && (!isMaterial || materialFamily)
        ? String.fromCodePoint(Glyphs.codes[name]) : ""
    textFormat: Text.PlainText
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    antialiasing: true
    color: tint
    renderType: smoothTransform ? Text.QtRendering : Text.NativeRendering
    font.family: isMaterial ? materialFamily : isNerd ? Theme.family : "Noto Sans Symbols 2"
    font.pixelSize: Math.round(size)
    font.weight: Font.Normal
    font.hintingPreference: Font.PreferNoHinting
    font.variableAxes: isMaterial ? ({
        FILL: 0, GRAD: Theme.lightMode ? 0 : -25, opsz: 24, wght: 400
    }) : ({})
    Behavior on tint { ColorAnimation { duration: 140 } }
}
