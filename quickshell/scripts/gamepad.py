#!/usr/bin/env python3
"""Game controllers for the shell (the Controllers singleton runs this).

Prints one JSON object per line:
  {"pads": [{"name", "mac", "battery", "charging"}]}  whenever that changes
  {"key": "up"}      navigation, only while a panel is open; directions repeat,
                     then with "repeat": true
  {"key": "guide"}   the PS / Xbox button was pressed on its own; sent on release
  {"held": ["south"], "left": [x, y], "right": [x, y]}  everything as it is, instead
                     of keys and chords, while the controller guide is open
  {"stick": [x, y]}  the right stick, -1 to 1, while the on-screen keyboard is open
  {"chord": "left"}  something was pressed while holding PS / Xbox
  {"combo": 8}       how many buttons unlock the lock screen, 0 for none; at the start
                     and when it changes
  {"unlock": true}   whether the buttons of a "check" were right
  {"active": true}   someone is playing; at most every ACTIVE_EVERY seconds
Reads on stdin, and ends when that closes:
  open 0|1|2|3       nothing, a panel, the on-screen keyboard or the controller
                     guide is open
  key KEY_A [shift] [ctrl] [alt] [super]   type a key, with a virtual keyboard
  combo south l1 …   unlock the lock screen with these buttons (PLACES); none: don't
  check south l1 …   see whether these are the ones
While something is open or PS / Xbox is held, no other app gets the controllers'
input (see Shield). Steam itself and games that read hidraw still do.
Needs no root: logind gives the logged-in user the gamepads' event devices.
"""
import glob
import hashlib
import hmac
import json
import os
import select
import sys
import time

try:
    from evdev import InputDevice, UInput, ecodes as e
except ImportError:
    sys.exit(3)     # python-evdev isn't installed; Controllers.qml doesn't retry

GUIDE_PRESS = 0.8       # longer was for a chord that never came
CLOSE_HOLD = 0.6        # PS + circle closes a window, so not on a mere tap
REPEAT_DELAY, REPEAT_EVERY = 0.26, 0.045
VOLUME_EVERY = 0.09     # 5% a step
STICK_ON, STICK_OFF = 0.5, 0.35
ACTIVE_EVERY = 5
SCAN_EVERY = 1
BATTERY_EVERY = 30
# The virtual pads Steam Input gives games. They repeat what the real controller
# does, so they're only here to be shielded along with it.
STEAM_PADS = {(0x28DE, 0x11FF)}

# By position, so A is the bottom button on every brand. The Xbox driver has
# north and west the other way round, see Pad.
BUTTONS = {
    e.BTN_SOUTH: "accept", e.BTN_EAST: "back",
    e.BTN_NORTH: "top", e.BTN_WEST: "west",
    e.BTN_TL: "pageUp", e.BTN_TR: "pageDown",
    e.BTN_TL2: "volumeDown", e.BTN_TR2: "volumeUp",
    e.BTN_START: "apps",
    e.BTN_DPAD_UP: "up", e.BTN_DPAD_DOWN: "down",
    e.BTN_DPAD_LEFT: "left", e.BTN_DPAD_RIGHT: "right",
}
# Buttons by place, for the controller guide
PLACES = {
    e.BTN_SOUTH: "south", e.BTN_EAST: "east", e.BTN_NORTH: "north", e.BTN_WEST: "west",
    e.BTN_TL: "l1", e.BTN_TR: "r1", e.BTN_TL2: "l2", e.BTN_TR2: "r2",
    e.BTN_THUMBL: "l3", e.BTN_THUMBR: "r3", e.BTN_SELECT: "select", e.BTN_START: "start", e.BTN_MODE: "ps",
    e.BTN_DPAD_UP: "up", e.BTN_DPAD_DOWN: "down", e.BTN_DPAD_LEFT: "left", e.BTN_DPAD_RIGHT: "right",
}
# Pressing the sticks in
STICK_BUTTONS = {e.BTN_THUMBL: "leftStick", e.BTN_THUMBR: "rightStick"}
REPEATS = {"up", "down", "left", "right", "pageUp", "pageDown", "volumeUp", "volumeDown"}
# On the on-screen keyboard, where west is backspace and the triggers shift and enter
KEYBOARD_REPEATS = {"up", "down", "left", "right", "pageUp", "pageDown", "accept", "west", "top"}


def emit(**msg):
    print(json.dumps(msg), flush=True)


class Combo:
    """The buttons that unlock the lock screen. Only a salted, slow hash of them is
    kept, in a file nobody else can read."""
    PATH = os.path.expanduser("~/.config/quickshell/controller-unlock")

    def __init__(self):
        try:
            with open(self.PATH) as f:
                saved = json.load(f)
            self.length, self.salt, self.hash = int(saved["length"]), bytes.fromhex(saved["salt"]), bytes.fromhex(saved["hash"])
        except (OSError, ValueError, KeyError, TypeError):
            self.length, self.salt, self.hash = 0, b"", b""

    def digest(self, buttons, salt):
        return hashlib.scrypt(" ".join(buttons).encode(), salt=salt, n=2 ** 14, r=8, p=1)

    def set(self, buttons):
        try:
            if buttons:
                salt = os.urandom(16)
                saved = {"length": len(buttons), "salt": salt.hex(), "hash": self.digest(buttons, salt).hex()}
                with open(os.open(self.PATH + ".new", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
                    json.dump(saved, f)
                os.replace(self.PATH + ".new", self.PATH)
            elif os.path.exists(self.PATH):
                os.remove(self.PATH)
        except OSError as err:
            print(f"controller unlock: {err}", file=sys.stderr, flush=True)
        self.__init__()             # what's really saved now
        emit(combo=self.length)

    def check(self, buttons):
        emit(unlock=self.length > 0 and len(buttons) == self.length
             and hmac.compare_digest(self.digest(buttons, self.salt), self.hash))


class Shield:
    """Keeps a controller's input from every other app while it's up"""
    def __init__(self, dev):
        self.dev = dev
        self.up = False
        self.before = {}

    def state(self):
        held = self.dev.active_keys()
        state = {(e.EV_KEY, k): int(k in held) for k in self.dev.capabilities().get(e.EV_KEY, [])}
        for axis, _ in self.dev.capabilities().get(e.EV_ABS, []):
            state[e.EV_ABS, axis] = self.dev.absinfo(axis).value
        return state

    def set(self, up):
        if up == self.up:
            return
        try:
            if up:
                self.before = self.state()
                self.dev.grab()
            elif self.dev.active_keys():
                return              # or a game would get the rest of this press
            else:
                self.dev.ungrab()
                self.replay()
        except OSError:
            pass                    # disconnected, or someone else has it
        self.up = up

    def replay(self):
        """Games still think what was held when the shield went up is held. The
        kernel only passes changes on, so go back to that and then to now."""
        now = self.state()
        changed = [k for k in now if now[k] != self.before.get(k, now[k])]
        for state in (self.before, now):
            for kind, code in changed:
                self.dev.write(kind, code, state[kind, code])
            if changed:
                self.dev.syn()
        self.drain()

    def drain(self):
        try:
            while True:
                for _ in self.dev.read():
                    pass
        except BlockingIOError:
            pass


class Pad:
    def __init__(self, dev):
        self.dev = dev
        self.shield = Shield(dev)
        caps = dev.capabilities()
        keys, self.axes = set(caps.get(e.EV_KEY, [])), dict(caps.get(e.EV_ABS, []))
        self.triggers = {}
        if e.BTN_TL2 not in keys:
            left, right = ((e.ABS_BRAKE, e.ABS_GAS) if e.ABS_GAS in self.axes else (e.ABS_Z, e.ABS_RZ))
            self.triggers = {left: "volumeDown", right: "volumeUp"}
        self.down = set()           # buttons held
        self.stick = [0.0, 0.0]
        self.right_axes = (e.ABS_RX, e.ABS_RY) if e.ABS_RX in self.axes else (e.ABS_Z, e.ABS_RZ)
        self.right, self.right_sent = [0.0, 0.0], [0.0, 0.0]
        self.held = {}              # where a repeating key comes from -> (key, next repeat)
        self.guide_at = None        # since when the PS / Xbox button is held
        self.combined = False       # something else was pressed meanwhile
        self.chord_held = {}
        self.close_at = None
        self.buttons, self.places = dict(BUTTONS), dict(PLACES)
        self.pushed = {}            # axes that act as buttons -> their place, or None
        self.guide_sent = None
        self.xbox = dev.info.vendor == 0x045E or "x-box" in dev.name.lower() or "xbox" in dev.name.lower()
        if self.xbox:
            self.places.update({e.BTN_NORTH: "west", e.BTN_WEST: "north"})
            self.buttons.update({e.BTN_NORTH: "west", e.BTN_WEST: "top"})

    def info(self):
        level, charging = -1, False
        node = os.path.basename(self.dev.path)
        for d in glob.glob(f"/sys/class/input/{node}/device/device/power_supply/*"):
            try:
                with open(d + "/capacity") as f:
                    level = int(f.read())
                with open(d + "/status") as f:
                    charging = f.read().strip() in ("Charging", "Full")
            except (OSError, ValueError):
                pass
        return {"name": self.dev.name, "mac": self.dev.uniq.upper(), "battery": level, "charging": charging,
                "xbox": self.xbox}

    def press(self, source, key, now, is_open):
        """The key `source` (a button or axis) stands for now, None for released"""
        if self.guide_at is not None:
            self.held.pop(source, None)
            self.combined = True
            self.chord(source, key, now)
            return
        old = self.held.get(source)
        if key == (old[0] if old else None):
            return
        self.held.pop(source, None)
        if key:
            self.held[source] = (key, now + REPEAT_DELAY)
            if is_open:
                emit(key=key)

    def chord(self, source, key, now):
        if source == e.BTN_EAST:
            self.close_at = now + CLOSE_HOLD if key else None
        old, self.chord_held[source] = self.chord_held.get(source), key
        if not key or key == old:
            return
        if source == "stick":
            emit(chord="stick" + key.capitalize())
        elif source != e.BTN_EAST:
            emit(chord=key)

    def guide(self, held, now):
        self.chord_held, self.close_at = {}, None
        if held:
            self.guide_at, self.combined = now, bool(self.down - {e.BTN_MODE})
            return
        # On release, so that holding it to think about a chord doesn't open the menu
        if self.guide_at is not None and not self.combined and now - self.guide_at <= GUIDE_PRESS:
            emit(key="guide")
        self.guide_at = None

    def tick(self, now, is_open):
        if self.close_at is not None and now >= self.close_at:
            self.close_at = None
            emit(chord="close")
        for source, (key, at) in list(self.held.items()):
            if key in (KEYBOARD_REPEATS if is_open == 2 else REPEATS) and now >= at:
                every = VOLUME_EVERY if key.startswith("volume") else REPEAT_EVERY
                self.held[source] = (key, now + every)
                if is_open:
                    emit(key=key, repeat=True)

    def deadlines(self, is_open):
        if self.close_at is not None:
            yield self.close_at
        yield from (at for key, at in self.held.values()
                    if key in (KEYBOARD_REPEATS if is_open == 2 else REPEATS))

    def sync_right(self, is_open):
        """Reports the right stick, in steps, as it changes hundreds of times a second"""
        now = [0.0, 0.0]
        if is_open == 2 and self.guide_at is None and max(map(abs, self.right)) > 0.2:
            now = [round(v, 1) for v in self.right]
        if now != self.right_sent:
            self.right_sent = now
            emit(stick=now)

    def sync_guide(self, is_open):
        if is_open != 3:
            if self.guide_sent:
                self.guide_sent = None
                emit(held=[], left=[0, 0], right=[0, 0])
            return
        # Nothing carries over from or to the other modes
        self.held.clear()
        self.guide_at = self.close_at = None
        held = [self.places[c] for c in self.down if c in self.places] + [p for p in self.pushed.values() if p]
        sticks = [[round(v, 1) if max(map(abs, s)) > 0.15 else 0 for v in s] for s in (self.stick, self.right)]
        held += [n for n, s in zip(("leftStick", "rightStick"), sticks) if max(map(abs, s)) > STICK_ON]
        state = {"held": sorted(set(held)), "left": sticks[0], "right": sticks[1]}
        if state != self.guide_sent:
            self.guide_sent = state
            emit(**state)

    def track(self, ev):
        """Where the sticks and the axes that act as buttons are"""
        if ev.type != e.EV_ABS or ev.code not in self.axes:
            return
        ax = self.axes[ev.code]
        pos = (ev.value - ax.min) / ((ax.max - ax.min) or 1)
        if ev.code == e.ABS_HAT0X:
            self.pushed[ev.code] = ("left", None, "right")[ev.value + 1]
        elif ev.code == e.ABS_HAT0Y:
            self.pushed[ev.code] = ("up", None, "down")[ev.value + 1]
        elif ev.code in self.triggers:
            self.pushed[ev.code] = {"volumeDown": "l2", "volumeUp": "r2"}[self.triggers[ev.code]] if pos > 0.5 else None
        elif ev.code in self.right_axes:
            self.right[ev.code == self.right_axes[1]] = pos * 2 - 1
        elif ev.code in (e.ABS_X, e.ABS_Y):
            self.stick[ev.code == e.ABS_Y] = pos * 2 - 1

    def event(self, ev, now, is_open):
        """Handles one event; True if it means someone is playing"""
        self.track(ev)
        if is_open == 3:
            if ev.type == e.EV_KEY and ev.value != 2:
                (self.down.add if ev.value else self.down.discard)(ev.code)
            self.sync_guide(is_open)
            return ev.type == e.EV_KEY
        if ev.type == e.EV_KEY and ev.value != 2:
            (self.down.add if ev.value else self.down.discard)(ev.code)
            if ev.code == e.BTN_MODE:
                self.guide(ev.value, now)
            elif ev.code in self.buttons:
                self.press(ev.code, self.buttons[ev.code] if ev.value else None, now, is_open)
            elif ev.code in STICK_BUTTONS:
                self.press(ev.code, STICK_BUTTONS[ev.code] if ev.value else None, now, is_open)
            return True
        if ev.type != e.EV_ABS or ev.code not in self.axes:
            return False
        if ev.code in (e.ABS_HAT0X, e.ABS_HAT0Y):
            names = ("left", "right") if ev.code == e.ABS_HAT0X else ("up", "down")
            self.press(ev.code, names[ev.value > 0] if ev.value else None, now, is_open)
            return True
        ax = self.axes[ev.code]
        pos = (ev.value - ax.min) / ((ax.max - ax.min) or 1)    # 0..1
        if ev.code in self.triggers:
            self.press(ev.code, self.triggers[ev.code] if pos > 0.5 else None, now, is_open)
            return pos > 0.5
        if ev.code in (e.ABS_X, e.ABS_Y):
            x, y = self.stick
            size = max(abs(x), abs(y))
            key = (("right" if x > 0 else "left") if abs(x) > abs(y) else ("down" if y > 0 else "up"))
            if size > STICK_ON:
                self.press("stick", key, now, is_open)
            elif size < STICK_OFF:
                self.press("stick", None, now, is_open)
        # Far enough out that a worn, drifting stick doesn't count
        return ev.code in (e.ABS_X, e.ABS_Y, e.ABS_RX, e.ABS_RY) and abs(pos * 2 - 1) > 0.5


class VirtualKeyboard(UInput):
    """evdev waits up to two seconds for permission to read the new device back,
    which we don't have and don't need; no button would work meanwhile"""
    def _find_device(self, fd):
        return None


class Keyboard:
    """The virtual keyboard the on-screen one types with"""
    def __init__(self):
        self.ui = None

    def connect(self):
        """Ahead of the first key, which would get lost while Hyprland sets it up"""
        if self.ui is None:
            try:
                self.ui = VirtualKeyboard({e.EV_KEY: range(1, 128)}, name="Qaskade on-screen keyboard")
            except Exception as err:    # no access to /dev/uinput
                print(f"on-screen keyboard: {err}", file=sys.stderr, flush=True)

    def type(self, name, *mods):
        self.connect()
        code = e.ecodes.get(name)
        if self.ui is None or code is None:
            return
        held = [{"shift": e.KEY_LEFTSHIFT, "ctrl": e.KEY_LEFTCTRL,
                 "alt": e.KEY_LEFTALT, "super": e.KEY_LEFTMETA}[m] for m in mods]
        for c, value in [(c, 1) for c in held + [code]] + [(c, 0) for c in [code] + held]:
            self.ui.write(e.EV_KEY, c, value)
            self.ui.syn()


def main():
    pads, steam_pads = {}, {}       # by path; Pads and Shields
    skipped = set()                 # paths that aren't gamepads
    is_open, last_info = 0, None
    keyboard, combo = Keyboard(), Combo()
    emit(combo=combo.length)
    next_scan = next_battery = next_active = 0
    buf = b""

    def scan():
        paths = set(glob.glob("/dev/input/event*"))
        skipped.intersection_update(paths)
        for path in paths - skipped - pads.keys() - steam_pads.keys():
            if not os.access(path, os.R_OK | os.W_OK):
                continue            # not ours, or udev hasn't got to it yet
            try:
                dev = InputDevice(path)
                gamepad = e.BTN_GAMEPAD in dev.capabilities().get(e.EV_KEY, [])
            except OSError:
                continue
            if gamepad and (dev.info.vendor, dev.info.product) in STEAM_PADS:
                steam_pads[path] = Shield(dev)
            elif gamepad:
                pads[path] = Pad(dev)
                keyboard.connect()
            else:
                dev.close()
                skipped.add(path)

    while True:
        now = time.monotonic()
        if now >= next_scan:
            before = set(pads)
            scan()
            next_scan = now + SCAN_EVERY
            if set(pads) != before:
                next_battery = 0
        if now >= next_battery:
            next_battery = now + BATTERY_EVERY
            info = [p.info() for p in pads.values()]
            if info != last_info:
                emit(pads=info)
                last_info = info

        for pad in pads.values():
            pad.tick(now, is_open)
            pad.sync_right(is_open)
            if is_open != 3:
                pad.sync_guide(is_open)
        shielded = bool(is_open) or any(p.guide_at is not None for p in pads.values())
        for shield in [p.shield for p in pads.values()] + list(steam_pads.values()):
            shield.set(shielded)

        until = min([next_scan, next_battery] + [t for p in pads.values() for t in p.deadlines(is_open)])
        by_fd = {p.dev.fd: path for path, p in [*pads.items(), *steam_pads.items()]}
        ready, _, _ = select.select([0, *by_fd], [], [], max(0, until - time.monotonic()))
        now = time.monotonic()
        for fd in ready:
            if fd == 0:
                data = os.read(0, 4096)
                if not data:
                    return
                *lines, buf = (buf + data).split(b"\n")
                for line in lines:
                    if line.startswith(b"open "):
                        is_open = int(line[5:])
                        if is_open == 2:
                            keyboard.connect()
                    elif line.startswith(b"key "):
                        keyboard.type(*line.decode().split()[1:])
                    elif line.startswith(b"combo"):
                        combo.set(line.decode().split()[1:])
                    elif line.startswith(b"check"):
                        combo.check(line.decode().split()[1:])
                continue
            if by_fd[fd] in steam_pads:
                try:
                    steam_pads[by_fd[fd]].drain()
                except OSError:     # gone
                    steam_pads.pop(by_fd[fd]).dev.close()
                continue
            pad = pads[by_fd[fd]]
            try:
                playing = [pad.event(ev, now, is_open) for ev in pad.dev.read()]
            except OSError:         # disconnected
                pad.sync_right(0)
                pad.sync_guide(0)
                pad.dev.close()
                del pads[by_fd[fd]]
                next_battery = 0
                continue
            if any(playing) and now >= next_active:
                next_active = now + ACTIVE_EVERY
                emit(active=True)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
