# Shinonome Shell

A Quickshell desktop shell for Hyprland on Gentoo. It provides a top bar, control center, app launcher, notifications, clipboard history, capture tools and a lock screen.

## Install

With GURU, `hyproverlay` and `d1shburn-overlay` enabled, add these Portage exceptions for the live version. For an existing overlay configuration, set its masters to `gentoo guru hyproverlay` in `repos.conf` if it overrides the repository default.

- `package.accept_keywords`: `=gui-apps/shinonome-shell-9999 **`
- `package.license`: `gui-apps/shinonome-shell PolyForm-Noncommercial-1.0.0`

```sh
sudo emerge --ask =gui-apps/shinonome-shell-9999
```

Follow Portage's prompts for unstable dependencies and USE flags. On OpenRC, start Hyprland in an elogind session with D-Bus and run PipeWire, PipeWire-Pulse and WirePlumber in the user session. The connectivity controls use NetworkManager and BlueZ. External monitor brightness uses optional `ddcutil`.

## Run

Launch `shinonome-shell` from Hyprland or use `shinonome-shell --daemonize` in its startup command. From a source checkout, run `./shinonome-shell` with the runtime dependencies installed.

Place wallpapers in the XDG Pictures directory under `Wallpapers` or set `SHINONOME_DEFAULT_WALLPAPER` to an image path. Matugen derives the accent from the selected wallpaper. Set `SHINONOME_NOTIFICATIONS=1` to enable the notification receiver when the D-Bus name is free. Screenshots and recordings go under the XDG Pictures and Videos directories. Gentoo's `system-auth` PAM policy handles unlocking.

Quickshell stores the selected wallpaper in `${XDG_DATA_HOME:-$HOME/.local/share}/shinonome-shell`. State and cache use the corresponding XDG directories. To also render application themes, put a Matugen configuration in `${XDG_CONFIG_HOME:-$HOME/.config}/shinonome-shell/matugen.toml` or set `SHINONOME_MATUGEN_CONFIG`.

```sh
shinonome-shell ipc call menu toggle calendar
```

Open **Equalizer** in **Now Playing** to enable PipeWire processing, choose a preset or adjust the ten bands and preamp. Use **Save Custom** to keep your own curve. Settings are stored in `${XDG_CONFIG_HOME:-$HOME/.config}/shinonome-shell/equalizer.json`. Processing follows the default output through WirePlumber smart filters.

The bundled Material Symbols font is licensed under Apache-2.0. See `licenses/`.

Shinonome Shell is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE). Use outside its permitted purposes requires separate permission from d1shburn. Earlier MIT releases retain their license.
