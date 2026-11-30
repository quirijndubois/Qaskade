#!/bin/bash
# Prints the Id of every registered StatusNotifierItem that comes from
# (Ayatana) AppIndicator, e.g. Steam and Solaar. Those libraries never pass
# Activate on to the app, so a left click can't raise its window; the tray
# launches the app's desktop entry instead, which raises the running instance.
items=$(busctl --user --json=short get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher \
    org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems 2>/dev/null \
    | grep -oE '"data":\[[^]]*\]' | grep -oE '"[^"]+"' | tr -d '"' | grep -v '^data$')

for entry in $items; do
    [[ $entry == */* ]] || continue
    svc=${entry%%/*}; path=/${entry#*/}
    [[ $path == /org/ayatana/NotificationItem/* ]] || continue
    busctl --user get-property "$svc" "$path" org.kde.StatusNotifierItem Id 2>/dev/null \
        | sed -n 's/^s "\(.*\)"$/\1/p'
done
