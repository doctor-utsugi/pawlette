# penreplay

The same pen strokes played into Pawlette and into Clip Studio Paint on the
tablet, so what each app makes of them can be compared: width along
pressure, tapers, what the stabilizer leaves and how far it lags.

- `strokes.py`: the test strokes (`ramp`, `tremor`, `flick`, `dot`), on the
  landscape screen, as commands for Android's own `/system/bin/uinput`: a
  virtual pen with the real one's ranges (pressure 0..16383), then its
  events in real time (about 250 samples a second arrive). No root needed:
  SELinux keeps the shell user from writing `/dev/input`, but that tool may
  make a device of its own.
- `penreplay.c`: the same events written straight into a `/dev/input`
  device (`strokes.py --raw`), for a rooted tablet.

```
python3 strokes.py ramp tremor flick dot > all.json && adb push all.json /data/local/tmp/
adb shell 'uinput - < /data/local/tmp/all.json'
```

`event9` is the XP-Pen tablet's `tct_stylus` (`adb shell getevent -pl`):
X 0..17194, Y 0..25790, pressure 0..16383. The tablet must be unlocked.
