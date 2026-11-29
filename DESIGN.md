# Shinonome Shell (東雲)

Shinonome Shell has a top bar, Control Center, calendar, and bottom drawers.

## Composition

A 42 logical-pixel rail sits 4 pixels below the top and 6 pixels inside each side. Its outer radius is 15 pixels. JetBrainsMono Nerd Font labels share one baseline with Material Symbols Rounded glyphs. Nine compact workspace dots sit at the far left, replacing the former star and window identity block. The active workspace is a softly elongated, fully filled Matugen accent pill; inactive dots distinguish occupied from empty spaces without text labels.

A cool Matugen tonal-spot palette supplies surface, hover, and text roles for the bar and menus. The current wallpaper supplies the dynamic accent and its matching foreground. The active numeric workspace uses the full opaque primary role. The bar’s media widget shares the clock’s surface and follows the current foreground and accent colors. Matugen uses a project-owned configuration, derives the accent when the wallpaper changes and falls back to the built-in palette.

Standard icons use Qt native text rendering with no hinting at logical control sizes. The bundled Apache-licensed font is a subset of Google's upstream Material Symbols Rounded, preserving its variable axes and retaining only glyphs used by the shell. Static icons use optical size 24, regular weight, and grade -25 in dark mode or 0 in light mode. Animated rotation uses Qt text rendering. The four-point star is a Unicode glyph and shares the Icon component.

The compact media widget (300 logical pixels normally) sits immediately to the left of the system metrics. Temperature, CPU usage and RAM rings are centered on the screen. The clock and English date follow the metrics, then keyboard layout, a volume readout, and a Wi-Fi and Bluetooth group. Available width determines date visibility and media text width.

Clicking the media surface opens a 540-pixel Now Playing panel aligned beneath it. The panel combines prominent artwork, the live symmetric spectrum, track metadata, a three-row synchronized lyric viewport, progress and independent transport controls. It shares the bar’s local lyric timeline and playback clock. The lyric viewport scrolls vertically to center the current phrase between dimmed neighboring phrases.

The active workspace pill slides between nine dot positions in 165 ms. Hover fades in about 100 ms. Playback controls use the same rounded hover fill on the media surface. The connectivity group highlights as one surface. Gauges ease between two-second samples. The lyric viewport has a fixed width. Each output measures and paginates subtitles to the width of its media widget. Bar captions rise through a 205 ms crossfade. Each fragment fits up to three measured words and compresses an oversized word to keep it whole. Timed words switch from muted to foreground as playback advances. Track title and artist share one line in that viewport and scroll horizontally when they exceed its width.

## Runtime and interactions

Launch with `shinonome-shell` in the Hyprland session.

- One layer-shell window per output reserves the bar height. The active compositor adapter drives workspaces, occupancy, per-output titles and keyboard layouts. Click a workspace or scroll to switch. Click the keyboard indicator to cycle layouts.
- MPRIS selects a playing player first. Previous, play/pause and next use the active MPRIS player. The visualizer sits between the artwork and caption. The installed CAVA process reads the default output monitor through PipeWire-Pulse while media plays. The centered bands grow equally in both directions. The audio envelope uses a 36 ms attack and 155 ms release. Lyrics resolve from embedded timestamped text, a local track’s sibling LRC or a matching local cached lyric. Enhanced LRC and cached word timings supply phrase boundaries and word emphasis. Line-only sources estimate word timings within the line window. The shared media service samples the MPRIS clock while lyrics are playing and responds to seeks while paused. The lyric worker watches the cache for new results. The last phrase stays visible through gaps until the next begins. Artist and title fill the time before the first lyric and serve as the fallback without a timeline. For tracks without local lyrics, Shinonome Shell sends the title, artist, album and duration to LRCLIB and caches synchronized results under the Shinonome Shell XDG cache. Set `SHINONOME_ONLINE_LYRICS=0` to disable network lookups.
- A single Python sampler reads Linux CPU accounting, available memory and CPU hwmon temperatures. A missing reading displays a dash. The temperature ring uses a 0–100 °C display scale.
- Wi-Fi and Bluetooth share one hover surface that opens Control Center with its lists collapsed. A connected Bluetooth audio device adds a white device icon to this group. The volume control shows the current output level, opens the audio panel on click and accepts wheel volume adjustments.
- The media surface and connectivity group expose activation signals. Transport controls have independent hit areas.
- The Now Playing equalizer expands below the transport controls. PipeWire runs ten peaking bands, preamp, automatic headroom and a soft output ceiling. WirePlumber inserts the smart filter on the default output path and handles routing when the output changes. The filter starts bypassed on a fresh install.

## Control Center and calendar

Control Center is 512 logical pixels wide, aligned to the upper right below the bar and inset 15 pixels from the bottom. The account header shows the avatar, username, operating system name, and session actions. Hovering the avatar reveals a restrained edit affordance; the centered image picker writes the chosen image atomically to `${XDG_DATA_HOME:-$HOME/.local/share}/shinonome-shell/avatar` and can restore the default user icon. Brightness and volume use icon-led sliders. Brightness is hidden when the system reports no controllable backlight. Hardware discovery happens once at startup: opening Control Center never repeats a potentially blocking DDC probe. Wi-Fi and Bluetooth tiles unfold independently scrollable lists, and selecting a network or device reveals its available actions vertically within the list. The notification inbox fills the remaining height and displays a bell with “No notifications” when empty.

Opening Control Center does not probe hardware repeatedly or subscribe to every PipeWire node. Full audio-node tracking is enabled only while the dedicated sound panel is open. Large menu layer surfaces remain opaque and are excluded from compositor blur to keep entry animation responsive.

The clock opens a separate calendar, centered below the clock. It presents a Monday-first grid, an accent for today, a selected date, and animated month navigation. The Today button restores the current month and selection. Select a date to expand its notes. Small dots mark dates with notes. Calendar reminders use the session notification service and offer Open, Done, and 5-, 15-, or 30-minute snoozes. Notes are stored in the Shinonome Shell XDG data directory.

The system gauges open a resources panel with three circular indicators for CPU temperature, CPU utilization, and memory usage. Each indicator displays the current reading above a two-minute graph from the bar sampler. The menu IPC identifier is `resources`.

The level OSD appears below the center of the top bar on the focused output. It shows PipeWire volume and mute changes, along with brightness changes reported by the backlight service. It fades away after 1.65 seconds and lets pointer events pass through.

Both windows share layer-shell transitions, Escape, and outside dismissal. The `menu` IPC target provides `open`, `close` and `toggle` for `control-center` and `calendar`. The `wifi` and `bluetooth` identifiers open Control Center at their lists. The `notifications` identifier focuses the inbox. For example, `shinonome-shell ipc call menu toggle calendar`.

The inbox and upper-right banners share a notification card. Up to four banners stack below the top bar on the output where the stack opened. A perimeter stroke shows each timed banner’s remaining lifetime and pauses with the countdown during hover, dragging or action expansion. Click a card to reveal application actions. Swipe horizontally to dismiss a notification. Expiring banners remain in the inbox. The inbox uses text controls for Clear and Do Not Disturb. Do Not Disturb suppresses banners while the inbox continues receiving.

Set `SHINONOME_NOTIFICATIONS=1` to enable the native receiver. It claims the session notification name when it is free. Individual dismissal and clear-all use the native notification lifecycle.

The `Compositor` service exposes normalized workspace state, titles, layout switching, focused output and logout. It selects the Hyprland, MangoWM or Niri adapter from the session environment. System-level actions use the existing login manager and lock handler. Calendar, notification and network components do not use compositor protocol.

## Bottom drawers and capture

The same menu IPC target accepts `clipboard`, `wallpapers`, `launcher`, and `screenshot`. Hyprland maps them to Super+C, Super+W, Super+Space, and Print. These routes contain no compositor-specific UI logic.

The launcher filters installed desktop entries and launches the selection. The wallpaper drawer lists images in the XDG Pictures directory under `Wallpapers`. The selected file is saved in the shell's data directory, displayed on its own layer with a 310 ms crossfade after loading, and used by Matugen.

Clipboard history holds text in memory and supports search, restoring, pinning and removing entries. Background capture prefers wl-paste, with Qt clipboard changes as the final fallback.

Print opens a bottom-centered capture chooser with keyboard navigation. The screen recording card reveals audio choices or stops an active recording. Screenshots use a full-output area selector followed by a rounded preview with Copy and Save actions; Ctrl+C and Ctrl+S remain available without on-screen hints, and a completed action closes the overlay. Files are saved to the XDG Pictures directory under `Screenshots`. Recording captures the current display into the XDG Videos directory under `Recordings`. A pulsing camera icon appears in the connectivity group, which continues to open Control Center during recording. The color picker is available through IPC and `Super+Shift+C`, copies a sampled HEX value, and confirms through the shell notification system. Shell-owned notification banners use one restrained shared sound.

## Notes

The `notes` menu opens a centered two-pane editor. It loads on demand, searches local notes by title and content, and stores formatted notes independently of calendar reminders in the Shinonome Shell XDG data directory. Use Ctrl+S to save immediately or leave the editor to save automatically.

## Session lock

Super+L and the Control Center lock action call the shell's `session lock` IPC route. Quickshell creates an ext-session-lock surface on each output using the current wallpaper. The lock and SDDM screens share a horizontal composition: large clock and date beside an elevated authentication card containing a password field. Unlocking uses Gentoo's `system-auth` PAM service.
