---
layout: home
title: Remote Access
---

# Remote Access

Two ways to use the Hyprland session from another machine. Both attach to the running session, so they only work once you're logged in.

| | wayvnc | Sunshine + Moonlight |
|---|---|---|
| Use | Quick admin, terminals, editing | Full desktop: video, audio, games |
| Transport | TCP, through an SSH tunnel | Forwarded TCP + UDP ports |
| Encoding | VNC (CPU) | H.264 / HEVC / AV1 on the GPU |
| Audio | No | Yes |

Hyprland has no RDP server (gnome-remote-desktop and krdp are tied to their own desktops), and RustDesk needs the RemoteDesktop portal for input, which xdg-desktop-portal-hyprland lacks.

## wayvnc over SSH

`hypr/conf/autostart.lua` starts `wayvnc 127.0.0.1 5900`. It only listens on localhost, so the SSH login is the authentication.

```bash
sudo pacman -S wayvnc
# on the client
ssh -N -L 5900:localhost:5900 <host>
vncviewer localhost:5900
```

wayvnc shows one monitor at a time: `wayvncctl output-cycle` switches, or start it with `-o <output>`.

## Sunshine + Moonlight

`hypr/conf/autostart.lua` starts `sunshine ~/.config/hypr/sunshine.conf`, so the settings live in the repo as `hypr/sunshine.conf`:

- `capture = wlr` captures through Hyprland's screencopy protocol. KMS capture would be more direct, but it finds no monitor while hypridle has the screens off, and Sunshine checks for a display before it runs `global_prep_cmd`, so connecting to an idle PC would fail.
- `origin_web_ui_allowed = lan` keeps the web UI (`https://localhost:47990`) off the internet.
- `wan_encryption_mode = 2` refuses unencrypted streams from outside the LAN.
- `global_prep_cmd` turns the screens back on when a stream starts, in case hypridle switched them off. Moonlight's input goes through uinput like a real device, so hypridle sees it as activity from then on.

Settings saved from the web UI are overwritten by the next `./install.sh`; edit `hypr/sunshine.conf` instead. The admin login, paired clients and certificates stay in `~/.config/sunshine/`.

### Setup

```bash
yay -S sunshine   # or sunshine-bin
# input through /dev/uinput (the package ships the udev rule)
sudo udevadm control --reload && sudo udevadm trigger
# the package's own user service would run a second instance with the default
# config; both write the same pairing state, so pairings get lost
systemctl --user mask --now app-dev.lizardbyte.app.Sunshine.service
```

Log in again, open the web UI to create the admin account, then add the host in Moonlight and enter its PIN under **PIN** in the web UI.

### Reaching it from outside

Moonlight connects straight to the PC: a DNS-only (not proxied) record points at the home IP, and the router forwards the stream ports to the PC. Cloudflare's proxy and tunnels only carry HTTP, so they can't carry the stream.

| Port | Protocol | Use |
|---|---|---|
| 47984 | TCP | HTTPS (paired clients) |
| 47989 | TCP | HTTP (pairing, server info) |
| 48010 | TCP | RTSP stream setup |
| 47998–48000 | UDP | Video, control, audio |

Never forward the web UI port (47990). A new client can only pair with a PIN entered in the web UI, so as long as the web UI is unreachable, nobody else can pair. To enter PINs from away, publish the web UI through a cloudflared tunnel (service `https://localhost:47990` with TLS verification off, since Sunshine's certificate is self-signed) behind a Cloudflare Access policy and add its URL to `csrf_allowed_origins` in `hypr/sunshine.conf`, or tunnel it over SSH (`ssh -L 47990:localhost:47990 <host>`).

In Moonlight, add the DNS name as the host. At home, Moonlight finds the PC on the LAN by itself.

---

[← Hypridle](hypridle.html) • [Kitty →](kitty.html)
