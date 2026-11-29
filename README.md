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

## VPN

On Gentoo, enable the shell's `vpn` USE flag. It installs sing-box, the system VPN controller, its Polkit policy and an OpenRC service for on-demand sessions. The kernel needs TUN and nftables support. The desktop session needs a running Polkit authentication agent. On other Linux distributions, package nftables and sing-box 1.14 with uTLS, install `helpers/vpn.py` as the root-owned executable `/usr/libexec/shinonome-vpn`, and install `packaging/vpn/org.shinonome.vpn.policy` under `/usr/share/polkit-1/actions/`. On OpenRC, install `packaging/vpn/shinonome-vpn.initd` as `/etc/init.d/shinonome-vpn`. The same controller manages sing-box directly on other init systems.

Run `shinonome-shell ipc call menu toggle vpn` or bind that command to Super+V. In **Subscriptions**, import the provider's HTTPS URL. The client reads plain or Base64-encoded lists of VLESS, VMess, Trojan, and Shadowsocks share links, including VLESS with REALITY. Countries appear when the provider includes a two-letter country code or a flag in the name. The latency action times a TCP connection to the server over the current network path.

The connection uses a system TUN for public IPv4 and IPv6, with DNS-over-HTTPS through the selected server. Private network traffic stays direct. A separate direct DNS-over-HTTPS resolver bootstraps the server hostname. The active desktop user authorizes changes through Polkit. Subscriptions persist in `${XDG_CONFIG_HOME:-$HOME/.config}/shinonome-shell/vpn` with permissions restricted to the user. The active backend configuration lives under `/run/shinonome-vpn/private`, and each boot begins disconnected.
