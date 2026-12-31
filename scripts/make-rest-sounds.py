#!/usr/bin/env python3
"""Makes the sounds of the end of a rest. They are synthesised here (no samples, so no licence question).

    python3 scripts/make-rest-sounds.py                    # writes the files of the app
    python3 scripts/make-rest-sounds.py --previews <dir>   # also wav + m4a copies and list.json

Needs numpy, and ffmpeg for the alarm files (IMA4 in CAF) and the previews.

Two files per sound in App/NextSet/Services/RestTimer/Sounds:
  RestSound<Name>.wav        the sound, 44.1 kHz 16 bit mono: open app and notification
  RestSound<Name>Alarm.caf   the sound again and again for 28 s: the alarm of "Ring like an alarm",
                             which may play a custom sound only once
"""
import argparse
import json
import shutil
import subprocess
import wave
from pathlib import Path

import numpy as np

RATE = 44_100
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "App/NextSet/Services/RestTimer/Sounds"
CEILING = 10 ** (-1.0 / 20)          # highest sample: -1 dBFS
TARGET_DB = -11.0                    # loudest 200 ms, K-weighted
ALARM_SECONDS = 28.0
RNG = np.random.default_rng(7)       # the same files on every run


def seconds(length):
    return np.arange(int(round(length * RATE))) / RATE


def partial(t, freq, amp, decay, attack=0.002, phase=0.0):
    """A sine that fades in over `attack` and dies away with the time constant `decay`."""
    rise = np.clip(t / attack, 0, 1)
    rise = 0.5 - 0.5 * np.cos(np.pi * rise)
    return amp * rise * np.exp(-t / decay) * np.sin(2 * np.pi * freq * t + phase)


def noise_burst(length, low, high, decay):
    """A short band of noise: the moment two things touch."""
    t = seconds(length)
    spectrum = np.fft.rfft(RNG.standard_normal(t.size))
    freqs = np.fft.rfftfreq(t.size, 1 / RATE)
    spectrum[(freqs < low) | (freqs > high)] = 0
    burst = np.fft.irfft(spectrum, t.size)
    burst /= np.max(np.abs(burst))
    return burst * np.exp(-t / decay) * np.clip(t / 0.0004, 0, 1)


def place(mix, sound, at, gain=1.0):
    start = int(round(at * RATE))
    end = min(mix.size, start + sound.size)
    mix[start:end] += gain * sound[: end - start]


def iron():
    """Two plates meeting: inharmonic ringing of a steel disc, hit twice."""
    def hit(base):
        t = seconds(1.1)
        modes = [(1.00, 1.00, .34), (1.006, .60, .30), (1.59, .75, .27), (2.14, .80, .24),
                 (2.65, .50, .17), (3.16, .45, .13), (4.06, .35, .09), (5.43, .22, .06), (6.8, .12, .04)]
        out = sum(partial(t, base * r, a, d, .0008, i * 1.3) for i, (r, a, d) in enumerate(modes))
        place(out, noise_burst(.05, 1500, 9000, .006), 0, 1.6)
        place(out, partial(seconds(.2), 190, 1.2, .03), 0)
        return out
    mix = np.zeros(int(1.3 * RATE))
    place(mix, hit(562), 0.0, 0.75)
    place(mix, hit(604), 0.17, 1.0)
    return mix


def bell():
    """A boxing ring bell, struck twice."""
    def strike():
        t = seconds(1.5)
        modes = [(.50, .25, .80), (1.00, 1.00, .60), (1.004, .55, .55), (1.19, .35, .40),
                 (1.50, .28, .35), (2.00, .70, .33), (2.003, .30, .30), (2.74, .38, .20),
                 (3.76, .25, .13), (4.07, .18, .11), (5.40, .10, .07)]
        out = sum(partial(t, 830 * r, a, d, .001, i * 0.9) for i, (r, a, d) in enumerate(modes))
        place(out, noise_burst(.03, 2500, 8000, .004), 0, 0.9)
        return out
    mix = np.zeros(int(1.9 * RATE))
    place(mix, strike(), 0.0, 0.85)
    place(mix, strike(), 0.30, 1.0)
    return mix


def beeps():
    """Three beeps high enough to be heard over music and iron."""
    length = 0.14
    t = seconds(length)
    edge = 0.008
    envelope = np.clip(t / edge, 0, 1) * np.clip((length - t) / (3 * edge), 0, 1)
    envelope = 0.5 - 0.5 * np.cos(np.pi * envelope)
    tone = sum(a * np.sin(2 * np.pi * 1568 * n * t) for n, a in [(1, 1.0), (2, .32), (3, .20), (4, .06)])
    tone += 0.25 * np.sin(2 * np.pi * 1575 * t)
    mix = np.zeros(int(0.74 * RATE))
    for i in range(3):
        place(mix, tone * envelope, 0.01 + i * 0.25)
    return mix


def chime():
    """Three soft notes upwards, like struck wooden bars."""
    def note(freq, decay):
        t = seconds(1.2)
        return (partial(t, freq, 1.0, decay, .006) + partial(t, freq * 1.002, .35, decay * .9, .006)
                + partial(t, freq * 2, .22, decay * .5, .004) + partial(t, freq * 3, .08, decay * .3, .004)
                + partial(t, freq * 4.2, .06, decay * .12, .002))
    mix = np.zeros(int(1.6 * RATE))
    place(mix, note(659.26, .30), 0.00, 0.85)
    place(mix, note(830.61, .32), 0.16, 0.85)
    place(mix, note(1318.51, .42), 0.32, 0.9)
    return mix


def deep():
    """Two low pulses. The harmonics carry it on the small speaker of a phone."""
    def pulse():
        t = seconds(0.62)
        parts = [(1, 1.0, .20), (2, .80, .17), (3, .60, .14), (4, .45, .11), (5, .25, .09), (6.02, .18, .07)]
        out = sum(partial(t, 146.83 * r, a, d, .014) for r, a, d in parts)
        return out + partial(t, 146.83 * 1.008, .5, .18, .014)
    mix = np.zeros(int(1.05 * RATE))
    place(mix, pulse(), 0.0, 0.9)
    place(mix, pulse(), 0.36, 1.0)
    return mix


def click():
    """Click-click: two small wooden knocks, discreet."""
    def knock(base):
        t = seconds(0.25)
        out = (partial(t, base, 1.0, .030, .0006) + partial(t, base * 1.51, .55, .018, .0006)
               + partial(t, base * 2.63, .30, .009, .0005) + partial(t, base * .5, .35, .026, .001))
        place(out, noise_burst(.012, 2000, 7000, .0022), 0, 0.7)
        return out
    mix = np.zeros(int(0.62 * RATE))
    place(mix, knock(1150), 0.01, 0.85)
    place(mix, knock(1320), 0.15, 1.0)
    return mix


#        id       file    English        Hebrew            make   dB to the target   fade out (s)
SOUNDS = [("iron", "Iron", "Iron", "ברזל", iron, 0.0, 0.45),
          ("bell", "Bell", "Ring bell", "גונג של זירה", bell, 0.0, 0.45),
          ("beeps", "Beeps", "Three beeps", "שלושה צפצופים", beeps, 0.0, 0.04),
          ("chime", "Chime", "Chime", "פעמון רך", chime, 0.0, 0.45),
          ("deep", "Deep", "Deep", "עמוק", deep, 0.0, 0.04),
          ("click", "Click", "Click-click", "קליק־קליק", click, 0.0, 0.04)]


def biquad(x, b, a):
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x.tolist()):
        out = b[0] * v + b[1] * x1 + b[2] * x2 - a[1] * y1 - a[2] * y2
        x2, x1, y2, y1 = x1, v, y1, out
        y[i] = out
    return y


def k_weighted(x):
    """The two filters of ITU-R BS.1770 (the values for 48 kHz, close enough at 44.1 kHz)."""
    shelf = biquad(x, (1.53512485958697, -2.69169618940638, 1.19839281085285),
                   (1.0, -1.69065929318241, 0.73248077421585))
    return biquad(shelf, (1.0, -2.0, 1.0), (1.0, -1.99004745483398, 0.99007225036621))


def loudness(x, window=0.2):
    """The loudest `window` of the sound, K-weighted, in dB."""
    power = k_weighted(x) ** 2
    size = int(window * RATE)
    total = np.concatenate([[0], np.cumsum(np.pad(power, (0, max(0, size - power.size))))])
    return -0.691 + 10 * np.log10(np.max(total[size:] - total[:-size]) / size)


def limit(x, drive):
    """Brings the peak to the ceiling; `drive` > 1 rounds the peaks off softly to gain loudness."""
    x = x / np.max(np.abs(x))
    if drive > 0:
        x = np.tanh(drive * x) / np.tanh(drive)
    return x * CEILING


def finish(raw, offset, ring_out):
    """Fades the edges to zero and brings the sound to the common loudness without clipping."""
    x = raw - np.mean(raw)
    head, tail = int(0.0008 * RATE), int(ring_out * RATE)
    x[:head] *= np.linspace(0, 1, head)
    x[-tail:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, tail))
    target = TARGET_DB + offset
    full = limit(x, 0)
    level = loudness(full)
    if level >= target:
        return full * 10 ** ((target - level) / 20)
    low, high = 0.0, 8.0
    for _ in range(14):
        middle = (low + high) / 2
        if loudness(limit(x, middle)) < target:
            low = middle
        else:
            high = middle
    return limit(x, high)


def write_wav(path, x):
    data = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def alarm_loop(x):
    """The sound with a pause, as often as it fits into 28 s."""
    once = np.concatenate([x, np.zeros(int(0.8 * RATE))])
    return np.tile(once, int(ALARM_SECONDS * RATE) // once.size)


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--previews", type=Path)
    options = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    listing = []
    for ident, stem, english, hebrew, make, offset, ring_out in SOUNDS:
        x = finish(make(), offset, ring_out)
        wav = OUT / f"RestSound{stem}.wav"
        write_wav(wav, x)
        temporary = OUT / f"{stem}.tmp.wav"
        write_wav(temporary, alarm_loop(x))
        ffmpeg("-i", str(temporary), "-c:a", "adpcm_ima_qt", "-fflags", "+bitexact", "-flags", "+bitexact",
               str(OUT / f"RestSound{stem}Alarm.caf"))
        temporary.unlink()
        print(f"{ident:6} {x.size / RATE:4.2f} s  peak {20 * np.log10(np.max(np.abs(x))):5.1f} dBFS"
              f"  loudest 200 ms {loudness(x):5.1f} dB  first/last sample {x[0]:.4f}/{x[-1]:.4f}")
        if options.previews:
            options.previews.mkdir(parents=True, exist_ok=True)
            shutil.copy(wav, options.previews / wav.name)
            m4a = options.previews / f"RestSound{stem}.m4a"
            ffmpeg("-i", str(wav), "-c:a", "aac", "-b:a", "160k", str(m4a))
            listing.append({"id": ident, "name_en": english, "name_he": hebrew, "file": m4a.name, "wav": wav.name})
    if options.previews:
        (options.previews / "list.json").write_text(json.dumps(listing, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
