pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property string desktop: Quickshell.env("XDG_CURRENT_DESKTOP").toLowerCase()
    readonly property var backend: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || desktop.includes("hyprland")
        ? Hypr : Quickshell.env("MANGO_INSTANCE_SIGNATURE") || desktop === "mango" ? Mango : Niri
    readonly property string focusedOutput: backend.focusedOutput
    readonly property string layoutName: backend.layoutName
    readonly property string layoutLabel: backend.layoutLabel
    readonly property var layouts: backend.layouts
    readonly property var logoutCommand: backend.logoutCommand
    function forOutput(output) { return backend.forOutput(output) }
    function titleFor(output) { return backend.titleFor(output) }
    function focus(id) { backend.focus(id) }
    function nextLayout() { backend.nextLayout() }
}
