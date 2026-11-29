pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string family: "JetBrainsMono Nerd Font"
    readonly property int barHeight: 42
    readonly property int controlHeight: 30
    property var generatedPalette: null
    PersistentProperties { id: preferences; reloadableId: "shinonome-shell-theme"; property bool light: false }
    property alias lightMode: preferences.light
    readonly property string variant: lightMode ? "light" : "dark"
    readonly property var palette: generatedPalette?.[variant] || {}
    readonly property string iconFamily: icons.status === FontLoader.Ready ? icons.name : ""

    FontLoader { id: icons; source: "../assets/MaterialSymbolsRounded-UI.ttf" }
    readonly property string captureIconFamily: captureIcons.status === FontLoader.Ready ? captureIcons.name : ""
    FontLoader { id: captureIcons; source: "../assets/MaterialSymbolsRounded-Capture.ttf" }
    readonly property string wallpaper: Wallpaper.path
    property string requestedWallpaper: ""
    onWallpaperChanged: themeUpdate.restart()
    // Matugen tonal-spot roles from the cool neutral seed #667990.
    readonly property var neutrals: ({
        dark: {
            surface: "#101418",
            low: "#1d2024",
            raised: "#272a2f",
            hover: "#32353a",
            ink: "#e0e2e8",
            subtext: "#c2c7cf",
            outline: "#8c9199",
            primary: "#9ecafc",
            onPrimary: "#003256"
        },
        light: {
            surface: "#f8f9ff",
            low: "#eceef4",
            raised: "#e6e8ee",
            hover: "#e0e2e8",
            ink: "#191c20",
            subtext: "#42474e",
            outline: "#73777f",
            primary: "#34618d",
            onPrimary: "#ffffff"
        }
    })
    readonly property var neutral: neutrals[variant]
    readonly property color surface: neutral.surface
    readonly property color low: neutral.low
    readonly property color raised: neutral.raised
    readonly property color hover: neutral.hover
    readonly property color ink: neutral.ink
    readonly property color white: neutrals.light.onPrimary
    readonly property color muted: mix(neutral.subtext, neutral.outline, 0.34)
    readonly property color primary: palette.primary || neutral.primary
    readonly property color onPrimary: palette.on_primary || neutral.onPrimary
    readonly property color selection: mix(raised, primary, 0.18)
    readonly property color recordingAccent: lightMode ? "#ab323b" : "#ff9295"

    // Keep the white lyric readable when the shell switches to light mode.
    readonly property color mediaSurface: neutrals.dark.low
    readonly property color mediaHover: neutrals.dark.hover
    readonly property color mediaText: white
    readonly property color mediaMuted: mix(mediaSurface, mediaText, 0.46)
    readonly property color mediaAccent: lightMode
        ? generatedPalette?.dark?.primary || neutrals.dark.primary : primary

    function mix(a, b, weight) {
        const overlay = Qt.color(b)
        return Qt.tint(a, Qt.rgba(overlay.r, overlay.g, overlay.b, weight))
    }
    Timer {
        id: themeUpdate
        interval: 180
        onTriggered: {
            if (generator.running) return
            if (!root.wallpaper) {
                root.generatedPalette = null
                return
            }
            root.requestedWallpaper = root.wallpaper
            const solid = /^#[0-9a-f]{6}$/i.test(root.wallpaper)
            const input = solid ? ["color", "hex", root.wallpaper] : ["image", root.wallpaper]
            const config = Quickshell.env("SHINONOME_MATUGEN_CONFIG") || Quickshell.shellPath("services/matugen.toml")
            generator.exec(["matugen", "-q", "-c", config,
                "--source-color-index", "0", "-t", "scheme-tonal-spot", "-m", "dark", "-j", "hex", ...input])
        }
    }
    Process {
        id: generator
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.wallpaper !== root.requestedWallpaper) return
                try {
                    const colors = JSON.parse(text).colors
                    const mapped = {}
                    for (const mode of ["dark", "light"]) {
                        const roles = {}
                        for (const key of Object.keys(colors)) roles[key] = colors[key]?.[mode]?.color
                        if (!roles.primary) continue
                        mapped[mode] = roles
                    }
                    if (mapped.dark) root.generatedPalette = mapped
                } catch (error) { console.warn("Shinonome Shell Matugen:", error.message) }
            }
        }
        stderr: StdioCollector {}
        onExited: code => {
            if (root.wallpaper !== root.requestedWallpaper) themeUpdate.restart()
            else if (code !== 0) {
                root.generatedPalette = null
                console.warn("Shinonome Shell could not derive a Matugen palette from the current wallpaper.")
            }
        }
    }
}
