import QtQuick
import QtQuick.Shapes
import "../services"

Shape {
    id: outline
    required property real progress
    required property real cornerRadius
    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    function contour() {
        const w = Math.max(0, width - 2), h = Math.max(0, height - 2)
        const r = Math.max(0, Math.min(cornerRadius - 1, w / 2, h / 2))
        const horizontal = w - 2 * r, vertical = h - 2 * r, arc = Math.PI * r / 2
        let length = Math.max(0, Math.min(1, progress)) * (2 * horizontal + 2 * vertical + 4 * arc)
        let x = 1 + r, y = 1
        let path = "M " + x + " " + y
        for (let side = 0; side < 4 && length > 0; side++) {
            const straight = side % 2 ? vertical : horizontal
            const distance = Math.min(straight, length)
            x += side === 0 ? distance : side === 2 ? -distance : 0
            y += side === 1 ? distance : side === 3 ? -distance : 0
            if (distance > 0) path += " L " + x + " " + y
            length -= distance
            if (length <= 0 || arc <= 0) continue
            const theta = Math.min(1, length / arc) * Math.PI / 2
            const along = r * Math.sin(theta), inward = r * (1 - Math.cos(theta))
            x += [along, -inward, -along, inward][side]
            y += [inward, along, -inward, -along][side]
            path += " A " + r + " " + r + " 0 0 1 " + x + " " + y
            length -= arc
        }
        return progress >= 1 ? path + " Z" : path
    }

    ShapePath {
        strokeColor: Theme.mix(Theme.surface, Theme.primary, 0.72)
        strokeWidth: 1.35
        capStyle: ShapePath.RoundCap
        fillColor: "transparent"
        PathSvg { path: outline.visible && outline.progress > 0 ? outline.contour() : "" }
    }
}
