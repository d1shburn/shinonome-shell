import QtQuick
import "../services"

Rectangle {
    implicitHeight: Theme.controlHeight
    height: implicitHeight
    radius: 13
    color: Theme.raised
    Behavior on color { ColorAnimation { duration: 135 } }
}
