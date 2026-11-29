# Shinonome Shell · 東雲

A Quickshell desktop shell for **Niri**, **Hyprland**, and **Mango**. A compact bar keeps the essentials in view, and rounded panels open on demand in colors drawn from your wallpaper.

[Install](#install) · [Run](#run) · [VPN](#vpn) · [Design](DESIGN.md)

## What you get

| Area | Features |
| --- | --- |
| **Desktop** | Per-monitor workspaces, live system gauges, wallpaper themes, and a session lock |
| **Control Center** | Volume, brightness, Wi-Fi, Bluetooth, and notifications in one place |
| **Now Playing** | Playback controls, synchronized lyrics, an audio spectrum, and a PipeWire equalizer |
| **Everyday tools** | App launcher, clipboard history, notes, calendar reminders, screenshots, and recording |

## Install

On Gentoo, enable **GURU**, **hyproverlay**, and **d1shburn-overlay**. If you override the latter's masters, use `gentoo guru hyproverlay`.

| Portage setting | Entry |
| --- | --- |
| `package.accept_keywords` | `=gui-apps/shinonome-shell-9999 **` |
| `package.license` | `gui-apps/shinonome-shell PolyForm-Noncommercial-1.0.0` |

```sh
sudo emerge --ask =gui-apps/shinonome-shell-9999
```

## Run

Start `shinonome-shell` from your compositor's startup configuration, or run `./shinonome-shell` from a source checkout with the runtime dependencies installed. On OpenRC, use an elogind session with D-Bus and start PipeWire, PipeWire-Pulse, and WirePlumber in your user session.

Click the clock for the calendar, the media widget for Now Playing, or the connectivity icons for Control Center. Set `SHINONOME_NOTIFICATIONS=1` in the shell environment to enable its notification receiver. Bind compositor shortcuts using the menu IPC.

```sh
shinonome-shell ipc call menu toggle launcher
```

## VPN

On Gentoo, set `gui-apps/shinonome-shell vpn` in `package.use`. On stable amd64, accept `net-vpn/sing-box-bin ~amd64` and `net-proxy/xray-core ~amd64` in `package.accept_keywords`. The VPN uses sing-box for the system TUN and Xray for VLESS REALITY, with OpenRC integration. It requires nftables support and a running Polkit agent.

```sh
shinonome-shell ipc call menu toggle vpn
```

Choose **Add subscription**, paste your provider's HTTPS URL, then test and connect to a server. Disconnect any other active TUN first. The menu supports VLESS (including REALITY), VMess, Trojan, and Shadowsocks. The Polkit dialog authorizes the system network changes needed to connect or disconnect.

## License

[PolyForm Noncommercial 1.0.0](LICENSE) · [Material Symbols font license](licenses/Material-Symbols-Apache-2.0.txt)
