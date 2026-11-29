# Shinonome Shell · 東雲

**A wallpaper-themed desktop shell for Niri, Hyprland, and Mango, built with Quickshell.**

[Installation](#installation) · [First launch](#first-launch) · [VPN](#vpn) · [Design](DESIGN.md)

- **Desktop** — per-monitor workspaces, live system gauges, Matugen colors, and a session lock.
- **Control Center** — volume, brightness, Wi-Fi, Bluetooth, and notifications.
- **Now Playing** — synchronized lyrics, a live spectrum, and a PipeWire equalizer.
- **Daily tools** — launcher, clipboard history, notes, calendar reminders, and screen capture.

## Installation

### Gentoo

Enable **GURU**, **hyproverlay**, and **d1shburn-overlay**. If you override the masters for `d1shburn-overlay`, use `gentoo guru hyproverlay`.

Add `=gui-apps/shinonome-shell-9999 **` to `package.accept_keywords` and `gui-apps/shinonome-shell PolyForm-Noncommercial-1.0.0` to `package.license`.

```sh
sudo emerge --ask =gui-apps/shinonome-shell-9999
```

> [!NOTE]
> On OpenRC, use an elogind session with D-Bus. Run PipeWire, PipeWire-Pulse, and WirePlumber in your user session.

## First launch

Add `shinonome-shell` to your compositor's startup configuration. For a source checkout with the runtime dependencies installed, run `./shinonome-shell`.

> [!TIP]
> Click the clock for the calendar, the media widget for Now Playing, or the connectivity icons for Control Center. Set `SHINONOME_NOTIFICATIONS=1` to enable the built-in notification receiver.

Use menu IPC in compositor keybinds. For example, this command toggles the launcher.

```sh
shinonome-shell ipc call menu toggle launcher
```

## VPN

On Gentoo, add `gui-apps/shinonome-shell vpn` to `package.use` before installing. On stable amd64, accept `~amd64` for `net-vpn/sing-box-bin` and `net-proxy/xray-core` in `package.accept_keywords`.

> [!IMPORTANT]
> System TUN needs nftables support and a running Polkit agent. Disconnect any other active TUN before connecting. The Polkit prompt authorizes system routing and DNS changes.

```sh
shinonome-shell ipc call menu toggle vpn
```

Choose **Add subscription**, paste your provider's HTTPS URL, then **Test** a server and connect. The menu supports **VLESS** (including **REALITY**), **VMess**, **Trojan**, and **Shadowsocks**. sing-box handles the system tunnel, and Xray handles VLESS REALITY on Gentoo.
