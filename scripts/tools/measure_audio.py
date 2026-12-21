"""Measures the sound files of assets/audio/ for scripts/audio/sound_files.gd.

For each .mp3: `start` is the time (seconds) of the first sample louder than
-30 dB under the file's peak, minus a 15 ms pre-roll; the files begin with a
silence (encoder delay, a quiet lead-in) that must be skipped, or the sound
lags behind the action. `gain_db` brings the peak to -3 dBFS, so every file
plays at a comparable level whatever its mastering.
Usage: python -I scripts/tools/measure_audio.py   (needs `pip install miniaudio`)
Copy the printed values into sound_files.gd (the table keeps them per file).
"""

import glob
import math
import os

import miniaudio

RATE = 44100
THRESHOLD_DB = -30.0
PRE_ROLL = 0.015
TARGET_PEAK_DB = -3.0

for path in sorted(glob.glob(os.path.join("assets", "audio", "*.mp3"))):
    samples = miniaudio.decode_file(
        path,
        output_format=miniaudio.SampleFormat.SIGNED16,
        nchannels=1,
        sample_rate=RATE,
    ).samples
    peak = max(abs(s) for s in samples)
    limit = peak * 10 ** (THRESHOLD_DB / 20)
    first = next(i for i, s in enumerate(samples) if abs(s) >= limit)
    start = max(0.0, first / RATE - PRE_ROLL)
    gain = TARGET_PEAK_DB - 20 * math.log10(peak / 32768)
    print(f"{os.path.basename(path):20s} start={start:.3f} gain_db={gain:+.1f}")
