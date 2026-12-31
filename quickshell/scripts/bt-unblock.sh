#!/bin/sh
# Turns Bluetooth on when rfkill blocks it: BlueZ refuses to power a blocked
# adapter, so lift the soft block first. Needs no root, the logged-in user may
# write /dev/rfkill. A hard block (a switch or key on the machine) can't be
# lifted from software, so that and any failure is reported instead.

fail() {
	notify-send -a Bluetooth -i bluetooth-disabled "Couldn't turn on Bluetooth" "$1"
	exit 1
}

err=$(rfkill unblock bluetooth 2>&1) || fail "$err"
rfkill -rno HARD list bluetooth | grep -qx blocked &&
	fail "It's blocked by a hardware switch or key on this machine."

# BlueZ takes a moment to notice that the block is gone.
for _ in 1 2 3 4 5 6 7 8 9 10; do
	bluetoothctl show | grep -q 'Powered: yes' && exit 0
	bluetoothctl power on >/dev/null 2>&1
	sleep 0.3
done
bluetoothctl show | grep -q 'Powered: yes' || fail "The adapter is unblocked but didn't power on."
