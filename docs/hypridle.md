---
layout: home
title: Hypridle
---

# Hypridle

Hypridle manages idle timeouts - turning off displays and locking the session after periods of inactivity.

---

## User Guide

### Default Behavior

| Idle time | Action |
|---|---|
| 4.5 minutes | Countdown in the middle of the screen |
| 5 minutes | Displays off, keyboard backlight disabled |
| ~17 minutes | Screen locked |

### Idle Warning

For the last 30 seconds before the displays turn off, a card in the middle of every screen counts down the seconds inside a draining ring, turning yellow for the final 10. Moving the mouse or pressing a key dismisses it and restarts the idle timer. The card lets clicks through and never takes keyboard focus.

### Fullscreen Windows

While any window is fullscreen, the idle timers are paused: the displays stay on and the session doesn't auto-lock. This comes from the `idle_inhibit = "fullscreen"` window rule in `hypr/conf/rules.lua`. Inhibit requests over D-Bus and systemd are still ignored (`ignore_dbus_inhibit` / `ignore_systemd_inhibit` in `hypridle.conf`).

### Sleep / Resume

When the system sleeps (e.g. laptop lid close), the screen locks immediately before sleep and the keyboard backlight re-enables on wake.

### Adjusting Timeouts

Edit `hypr/hypridle.conf` and change the `timeout` values (in seconds), then re-run `./install.sh` to sync.

---

## Internals

**File:** `hypr/hypridle.conf`

```ini
listener {
    timeout    = 270
    on-timeout = qs ipc call idle warn 30
    on-resume  = qs ipc call idle cancel
}
```

```ini
general {
    before_sleep_cmd = qs ipc call lock lock && solaar config "MX Mechanical Mini" backlight Disabled
    unlock_cmd       = solaar config "MX Mechanical Mini" backlight Enabled
}

listener {
    timeout    = 300
    on-timeout = hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })' && solaar config "MX Mechanical Mini" backlight Disabled
    on-resume  = hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })'  && solaar config "MX Mechanical Mini" backlight Enabled
}

listener {
    timeout    = 1000
    on-timeout = qs ipc call lock lock
}
```

### before_sleep_cmd

Runs immediately when the system suspends. Uses Quickshell IPC (`qs ipc call lock lock`) to engage the Wayland session lock before the system sleeps, ensuring the screen is locked on wake.

Also uses `solaar` to disable the `MX Mechanical Mini` keyboard backlight on sleep and re-enable it on wake. The `solaar` commands are specific to this hardware - remove or adapt them for your setup.

### Warning Listener (270s)

At 4.5 minutes idle, `qs ipc call idle warn 30` starts a 30-second countdown until the display listener fires. `shell.qml` keeps the countdown state and passes it to `windows/IdleWarning.qml`: one unanchored `PanelWindow` per screen on the Overlay layer, which the compositor centers. An empty input `mask` makes it click-through. On any input, hypridle runs `on-resume`, and `qs ipc call idle cancel` fades the card out. If the cancel never arrives, the card hides itself 5 seconds after the countdown ends. When you change the display timeout, keep this one 30 seconds before it, or pass the gap you choose to `warn`.

### Display Listener (300s)

At 5 minutes idle, `hyprctl dispatch hl.dsp.dpms(...)` turns off all connected displays via DPMS. On resume, the same command re-enables them.

### Lock Listener (1000s)

At ~17 minutes idle, `qs ipc call lock lock` triggers the Quickshell lock screen via IPC (same path as `Alt + Delete`).

---

[← Hyprland Config](hyprland.html) • [Kitty →](kitty.html)
