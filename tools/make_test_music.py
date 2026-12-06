"""Writes a test-tone WAV file: make_test_music.py FILE SECONDS [FREQ].

The audio is a quiet sine tone, 8-bit mono at a low rate, so even a
five-minute song is a small file and the screenshots show real lengths.
"""
import math
import sys
import wave

RATE = 4000

path, seconds = sys.argv[1], int(sys.argv[2])
freq = int(sys.argv[3]) if len(sys.argv) > 3 else 220
period = bytes(
    128 + int(24 * math.sin(2 * math.pi * freq * t / RATE)) for t in range(RATE)
)
with wave.open(path, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(1)
    w.setframerate(RATE)
    for _ in range(seconds):
        w.writeframes(period)
