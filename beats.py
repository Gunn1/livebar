#!/usr/bin/env python3
"""Prints how loud five parts of the sound are (low to high, 0-100), 30 times a second, for Beat.qml.
  beats.py [DEVICE]     DEVICE: what to listen to. Normally whatever is playing on the default output."""
import math, subprocess, sys

RATE, SIZE = 8000, 266                                       # 266 samples: about 1/30 second
BANDS = [(60, 100), (160, 260), (420, 640), (950, 1400), (2100, 3000)]
turns = [[2 * math.cos(2 * math.pi * f / RATE) for f in band] for band in BANDS]
device = sys.argv[1] if len(sys.argv) > 1 else "@DEFAULT_MONITOR@"
rec = subprocess.Popen(["parec", "--device=" + device, "--client-name=livebar-beats", "--format=s16le", f"--rate={RATE}", "--channels=1", "--latency-msec=33", "--raw"], stdout=subprocess.PIPE)

def loud(samples, turn):
    """Strength of one pitch in the samples (the Goertzel algorithm)."""
    a = b = 0.0
    for s in samples: a, b = s + turn * a - b, a
    return math.sqrt(max(0, a * a + b * b - turn * a * b)) / SIZE

peak, shown = [150.0] * 5, [0.0] * 5
quiet = False
try:
    while len(chunk := rec.stdout.read(SIZE * 2)) == SIZE * 2:
        samples = memoryview(chunk).cast("h")
        for i, band in enumerate(turns):
            v = max(loud(samples, t) for t in band)
            peak[i] = max(v, peak[i] * .995, 150)            # each part is measured against its own recent loudest
            shown[i] = max(100 * v / peak[i], shown[i] * .8)   # jump up at once, fall slowly
        out = [round(v) for v in shown]
        if any(out) or not quiet: print(*out, flush=True)    # say nothing while it's silent
        quiet = not any(out)
except (BrokenPipeError, KeyboardInterrupt): pass
finally: rec.kill()
