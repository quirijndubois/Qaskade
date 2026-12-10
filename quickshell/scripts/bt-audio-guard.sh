#!/bin/sh
# Keeps Bluetooth headphones usable as an output. WirePlumber remembers each
# card's last profile, and something (librepods' ear detection) can leave that
# at "off", so the device connects without a sink. Whenever a Bluetooth card
# appears with profile "off", switch it to its best available profile (A2DP
# beats headset mode on priority). Only new cards are touched, so turning the
# profile off while connected still works.

fix() {
	pactl -f json list cards 2>/dev/null | jq -r '
		.[] | select((.name | startswith("bluez_card.")) and .active_profile == "off")
		| .name + " " + ([.profiles | to_entries[] | select(.key != "off" and .value.available)]
		                 | max_by(.value.priority) | .key // "")' |
	while read -r card profile; do
		[ -n "$profile" ] && pactl set-card-profile "$card" "$profile"
	done
}

while :; do
	fix
	# Give WirePlumber a moment to restore the saved profile before checking.
	pactl subscribe 2>/dev/null | while read -r line; do
		case "$line" in
			*"'new' on card"*) sleep 1; fix ;;
		esac
	done
	# pactl exits when PipeWire restarts; reconnect.
	sleep 2
done
