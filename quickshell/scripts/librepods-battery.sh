#!/bin/bash
# Prints librepods' AirPods battery line, e.g. "Left: 85%, Right: 90%, Case: 40%"
# or "Headset: 70%". librepods has no API for it; the only place it publishes
# the levels is its StatusNotifierItem tooltip, so read that off the session bus.
# Prints nothing when librepods isn't running or has no reading yet.
pgrep -x librepods >/dev/null || exit 0

for conn in $(busctl --user list --no-legend 2>/dev/null | awk '$3 == "librepods" && $1 ~ /^:/ {print $1}'); do
    line=$(busctl --user --json=short get-property "$conn" /StatusNotifierItem \
        org.kde.StatusNotifierItem ToolTip 2>/dev/null \
        | grep -oE '"Battery Status: [^"]*"' | sed 's/^"Battery Status: //; s/"$//')
    if [ -n "$line" ]; then
        printf '%s\n' "$line"
        exit 0
    fi
done
