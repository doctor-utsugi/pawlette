#!/usr/bin/env python3
"""Pen strokes as input events for penreplay, in the pen's own units.

A stroke is a list of (x, y, pressure 0..1, t_ms) in the panel's natural
(portrait) pixels; the pen hovers in first, touches, follows the points at
their times, and lifts. Each test stroke here is the same in every app it
is played into, which is the point: the results can be compared.
"""
import math
import sys

EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
SYN_REPORT = 0
BTN_TOUCH, BTN_DIGI = 0x14A, 0x140
ABS_X, ABS_Y, ABS_PRESSURE, ABS_TILT_X, ABS_TILT_Y = 0, 1, 0x18, 0x1A, 0x1B
SCALE_X, SCALE_Y = 17194 / 1440, 25790 / 2160  # the pen's units per panel pixel
PMAX = 16383


ROTATION = 90  # the screen as the apps hold it: landscape, turned a quarter from the panel's portrait


def to_panel(x, y):
    """A point on the landscape screen, in the panel's natural portrait pixels."""
    if ROTATION == 90:
        return 1440 - y, x
    if ROTATION == 270:
        return y, 2160 - x
    return x, y


def events(stroke, rate_hz=240):
    stroke = [(*to_panel(x, y), p, t) for (x, y, p, t) in stroke]
    out = []
    def ev(delay_us, t, c, v):
        out.append(f"{int(delay_us)} {t} {c} {int(v)}")
    def at(x, y, p, delay_us):
        ev(delay_us, EV_ABS, ABS_X, x * SCALE_X)
        ev(0, EV_ABS, ABS_Y, y * SCALE_Y)
        ev(0, EV_ABS, ABS_PRESSURE, max(0.0, min(1.0, p)) * PMAX)
        ev(0, EV_SYN, SYN_REPORT, 0)
    x0, y0 = stroke[0][0], stroke[0][1]
    ev(20000, EV_KEY, BTN_DIGI, 1)  # hovering in
    at(x0, y0, 0.0, 0)
    for k in range(3):
        at(x0, y0, 0.0, 8000)
    ev(8000, EV_KEY, BTN_TOUCH, 1)
    last_t = stroke[0][3]
    for (x, y, p, t) in stroke:
        at(x, y, p, (t - last_t) * 1000)
        last_t = t
    xe, ye = stroke[-1][0], stroke[-1][1]
    ev(4000, EV_ABS, ABS_PRESSURE, 0)
    ev(0, EV_KEY, BTN_TOUCH, 0)
    ev(0, EV_SYN, SYN_REPORT, 0)
    at(xe, ye, 0.0, 8000)
    ev(8000, EV_KEY, BTN_DIGI, 0)
    ev(0, EV_SYN, SYN_REPORT, 0)
    return out


def line(a, b, ms, pressure, rate_hz=240, wobble=0.0, wobble_hz=10.0):
    """From a to b over ms, pressure(u) along it, an optional tremor across."""
    n = max(2, int(ms * rate_hz / 1000))
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    pts = []
    for i in range(n + 1):
        u = i / n
        t = u * ms
        w = wobble * math.sin(2 * math.pi * wobble_hz * t / 1000.0)
        pts.append((a[0] + dx * u + nx * w, a[1] + dy * u + ny * w, pressure(u), t))
    return pts


# On the landscape screen (2160 x 1440), in the middle where both apps show
# their canvas.
TESTS = {
    # Pressure from nothing to full and back: width along pressure, tapers.
    "ramp": lambda: line((980, 400), (1440, 400), 900, lambda u: math.sin(math.pi * u)),
    # Even pressure, slow, with a 10 Hz tremor of 2 px: what the stabilizer leaves, and its lag.
    "tremor": lambda: line((980, 650), (1440, 650), 4000, lambda u: 0.6, wobble=2.0),
    # A fast flick at even pressure: lag at speed.
    "flick": lambda: line((980, 900), (1440, 900), 200, lambda u: 0.6),
    # A band of ink along the ramp's row, at full pressure, for an eraser's ramp to bite into.
    "base": lambda: line((940, 400), (1480, 400), 700, lambda u: 1.0),
    # A quick line that stops and holds still two seconds before lifting:
    # whether the ink catches up with a pen held down (seen mid-hold).
    "hold": lambda: line((980, 400), (1440, 400), 300, lambda u: 0.7) + [(1440, 400, 0.7, 300 + k * 4.0) for k in range(1, 500)],
    # A ring with a small gap (about 6 px on screen), and a tap in its middle:
    # whether a fill closes the gap or floods out through it.
    "ring": lambda: [(1210 + math.cos(math.radians(a)) * 150, 700 + math.sin(math.radians(a)) * 150, 0.8, a * 4.0) for a in range(0, 358)],
    "tap_in": lambda: [(1210, 700, 0.8, 0.0), (1210, 700, 0.8, 40.0)],
    # For a vector eraser's "up to the crossing": a level line, a line crossing
    # it, a line that stops on it (a T), and a touch on the level line's left
    # end to erase from.
    "line_a": lambda: line((980, 650), (1440, 650), 500, lambda u: 0.8),
    "line_b": lambda: line((1300, 500), (1300, 800), 400, lambda u: 0.8),
    "line_t": lambda: line((1120, 500), (1120, 646), 300, lambda u: 0.8),
    "erase_here": lambda: line((1010, 640), (1010, 660), 60, lambda u: 0.8),
    # For pencils (pencil.py): a slow even line (its grain, edge and density), the same
    # line quick (whether speed changes the ink), a line crossing the slow one later (how
    # two strokes build up) and a scribble going back over itself (how one stroke does).
    "even_slow": lambda: line((980, 650), (1440, 650), 2000, lambda u: 0.6),
    "even_fast": lambda: line((980, 900), (1440, 900), 250, lambda u: 0.6),
    "cross": lambda: line((1360, 560), (1360, 740), 600, lambda u: 0.6),
    "scribble": lambda: [pt for k in range(4) for pt in [(p[0], p[1], p[2], p[3] + k * 700)
            for p in line((1000, 1100) if k % 2 == 0 else (1300, 1100), (1300, 1100) if k % 2 == 0 else (1000, 1100), 700, lambda u: 0.6)]],
    # For latency (lag.py): a long line at a steady quick pace, the pen's place shown by the
    # system (show_touches) to measure how far the ink trails it, frame by frame.
    "lag": lambda: line((700, 700), (1500, 700), 600, lambda u: 0.6),
    # A tap: a dot.
    "dot": lambda: [(1210, 1100, 0.6, 0.0), (1210, 1100, 0.6, 30.0)],
}

import json

ABS_NAMES = {ABS_X: "ABS_X", ABS_Y: "ABS_Y", ABS_PRESSURE: "ABS_PRESSURE"}
KEY_NAMES = {BTN_TOUCH: "BTN_TOUCH", BTN_DIGI: "BTN_TOOL_PEN"}


def uinput(strokes):
    """The strokes as commands for Android's own /system/bin/uinput (SELinux
    lets the shell user write no /dev/input device, but this tool may make
    a virtual one): a pen with the real one's ranges, then its events with
    their delays."""
    out = [{"id": 1, "command": "register", "name": "penreplay stylus", "vid": 0x1234, "pid": 0x5678, "bus": "usb",
            # (UI_SET_EVBIT 100, UI_SET_KEYBIT 101, UI_SET_ABSBIT 103, UI_SET_PROPBIT 110: the tool takes numbers only)
            "configuration": [
                {"type": 100, "data": [EV_KEY, EV_ABS]},
                {"type": 101, "data": [BTN_TOUCH, BTN_DIGI, 0x14B]},
                {"type": 103, "data": [ABS_X, ABS_Y, ABS_PRESSURE]},
                {"type": 110, "data": [1]}],  # INPUT_PROP_DIRECT
            "abs_info": [
                {"code": ABS_X, "info": {"value": 0, "minimum": 0, "maximum": 17194, "fuzz": 0, "flat": 0, "resolution": 39}},
                {"code": ABS_Y, "info": {"value": 0, "minimum": 0, "maximum": 25790, "fuzz": 0, "flat": 0, "resolution": 39}},
                {"code": ABS_PRESSURE, "info": {"value": 0, "minimum": 0, "maximum": PMAX, "fuzz": 0, "flat": 0, "resolution": 0}}]},
           {"id": 1, "command": "delay", "duration": 1500}]  # the system takes the new device in
    pending = []
    for stroke in strokes:
        for line in events(stroke):
            delay_us, t, c, v = (int(x) for x in line.split())
            if delay_us and pending:
                out.append({"id": 1, "command": "inject", "events": pending})
                pending = []
            if delay_us:
                out.append({"id": 1, "command": "delay", "duration": max(1, round(delay_us / 1000))})
            pending += [t, c, v]
    if pending:
        out.append({"id": 1, "command": "inject", "events": pending})
    out.append({"id": 1, "command": "delay", "duration": 300})
    return "\n".join(json.dumps(o) for o in out)


if __name__ == "__main__":
    args = sys.argv[1:]
    for a in list(args):
        if a.startswith("--rot="):  # the display's turn now: adb shell dumpsys input | grep orientation= (1: 90, 3: 270)
            ROTATION = int(a.split("=")[1])
            args.remove(a)
    raw = "--raw" in args  # input_event lines for penreplay (needs a writable /dev/input, i.e. root)
    names = [a for a in args if a != "--raw"] or list(TESTS)
    if raw:
        for name in names:
            print("\n".join(events(TESTS[name]())))
    else:
        print(uinput([TESTS[n]() for n in names]))
