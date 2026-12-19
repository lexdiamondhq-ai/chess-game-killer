"""Re-balances the shipped sound files against each other (2026-12-18). No new sounds:
every file is the one already in the app, decoded, changed as below, and written back in its
own format (MP3, same sample rate, channels and bit rate).

Usage: python3 scripts/rebalance_sounds.py <originals-dir> <output-dir>

<originals-dir> holds the files as they were BEFORE this script ever ran (git: the commit
before "Sounds: re-levelled ..."). Never run it on its own output: the cuts would add up.
Needs ffmpeg (with libmp3lame) and numpy.

What it does, and why (measured in /analysis/raw/41-audio-measured.md):
- move-clock: -10.5 dB, so a plain move in a timed rival game sits between a soft move
  and a capture instead of 5 to 14 dB over them.
- victory, defeat, game-over, win: -6 to -8.7 dB each, so every ending is heard about 6 dB
  over a plain move at the volumes SoundPlayer already uses. victory also gets a 40 ms
  fade at its very end (it used to stop on a tick).
- checkmate-horn: nothing in it was above 1 kHz, so a phone's own speaker played almost
  none of it. A layer of its own overtones (600 Hz to 2.5 kHz) is drawn out of the horn and
  mixed in, the rumble under 50 Hz is rolled off, and it is levelled with the other endings.
- music-home: the 6 to 8 s of near silence around the loop point is closed by laying the
  last chord's fade over the first notes, and the file now begins and ends inside the
  piece's own rest, so a player that leaves a small gap when it loops has nothing to cut.
"""
import os
import subprocess
import sys

import numpy as np

# Plain level cuts, in dB.
CUTS = {
    "move-clock": -10.5,
    "victory": -8.7,
    "defeat": -7.5,
    "game-over": -6.3,
    "win": -6.0,
}
# The horn after its new overtones, by the same measure as the endings above
# (the mean of its loudest 50 ms and loudest 200 ms, in dBFS RMS).
HORN_LEVEL = -21.9


def probe(path: str) -> tuple[int, int, int]:
    """Sample rate, channels and bit rate of the first audio stream."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
         "stream=sample_rate,channels,bit_rate", "-of", "csv=p=0", path],
        capture_output=True, text=True, check=True).stdout.strip().split(",")
    return int(out[0]), int(out[1]), int(out[2])


def decode(path: str) -> tuple[np.ndarray, int, int, int]:
    rate, channels, bits = probe(path)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f64le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float64).reshape(-1, channels).copy(), rate, channels, bits


def encode(samples: np.ndarray, rate: int, channels: int, bits: int, path: str) -> None:
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f64le", "-ar", str(rate), "-ac", str(channels),
         "-i", "-", "-c:a", "libmp3lame", "-b:a", str(bits), "-ar", str(rate), "-ac", str(channels),
         "-map_metadata", "-1", "-write_xing", "1", path],
        input=samples.astype(np.float64).tobytes(), check=True)


def gain(db: float) -> float:
    return 10 ** (db / 20)


def window_rms(samples: np.ndarray, rate: int, ms: float) -> float:
    """The loudest stretch of `ms`, in dBFS RMS (power averaged over the channels)."""
    n = int(rate * ms / 1000)
    power = (samples ** 2).mean(axis=1)
    total = np.concatenate([[0.0], np.cumsum(power)])
    return 10 * np.log10(((total[n:] - total[:-n]) / n).max() + 1e-20)


def level(samples: np.ndarray, rate: int) -> float:
    return (window_rms(samples, rate, 50) + window_rms(samples, rate, 200)) / 2


def band(mono: np.ndarray, rate: int, low: float, high: float, order: int = 2) -> np.ndarray:
    """Zero-phase band-pass with gentle (Butterworth-shaped) slopes, done in the spectrum."""
    spectrum = np.fft.rfft(mono)
    f = np.fft.rfftfreq(len(mono), 1 / rate)
    f[0] = 1e-9
    shape = 1 / np.sqrt(1 + (low / f) ** (2 * order)) if low else np.ones_like(f)
    if high:
        shape = shape / np.sqrt(1 + (f / high) ** (2 * order))
    return np.fft.irfft(spectrum * shape, len(mono))


def horn(samples: np.ndarray, rate: int) -> np.ndarray:
    mono = samples.mean(axis=1)  # both sides of the file are the same
    body = band(mono, rate, 50, 0, order=1)  # the gentle high-pass
    # The horn's own middle (its overtones from 130 Hz up), driven so it grows new overtones
    # the way brass brightens as it is blown harder: tanh for the odd ones, a square for the even.
    middle = band(mono, rate, 130, 1100)
    drive = middle / np.abs(middle).max()
    grown = np.tanh(6 * drive) + 0.6 * (drive * 3) ** 2 / (1 + (drive * 3) ** 2)
    overtones = band(grown - grown.mean(), rate, 650, 2400)
    # The little it already had from 500 to 1000 Hz, lifted with it.
    lifted = band(mono, rate, 500, 1000)
    body_rms = np.sqrt((body ** 2).mean())
    mix = (body
           + lifted * gain(8.0)
           + overtones * (body_rms / np.sqrt((overtones ** 2).mean())) * gain(-7.0))
    # The file's own fade-in and fade-out, kept: the new layer follows the horn's level already.
    out = np.stack([mix, mix], axis=1) if samples.shape[1] == 2 else mix[:, None]
    return out * gain(HORN_LEVEL - level(out, rate))


def home_music(samples: np.ndarray, rate: int) -> np.ndarray:
    """One seamless turn of the piece. The first note begins 1.34 s into the old file and the
    last chord is gone by about 89 s; `turn` seconds after the start the same music comes round
    again, so the end's fade lies over the opening notes (plain adding, no fades: the old file
    is digital silence at both ends, so the sum is the same at every point of the circle).
    Then the circle is cut at the quietest point of the piece's own rest (about 7.6 s into the
    old file), so the file starts and stops in near silence."""
    start, turn = 1.30, 82.75
    a, n = int(start * rate), int(turn * rate)
    loop = samples[a:a + n].copy()
    tail = samples[a + n:]
    loop[:len(tail)] += tail
    # The quietest 100 ms between 6.5 s and 8.5 s of the old file.
    lo, hi, w = int((6.5 - start) * rate), int((8.5 - start) * rate), int(0.1 * rate)
    power = (loop[lo:hi] ** 2).mean(axis=1)
    total = np.concatenate([[0.0], np.cumsum(power)])
    cut = lo + int(np.argmin(total[w:] - total[:-w])) + w // 2
    # ...and at a zero crossing of the left side, so even a hard join cannot tick.
    near = loop[cut:cut + rate // 50, 0]
    crossing = np.where(np.signbit(near[:-1]) != np.signbit(near[1:]))[0]
    cut += int(crossing[0]) + 1 if len(crossing) else 0
    return np.concatenate([loop[cut:], loop[:cut]])


def main() -> None:
    source, out = sys.argv[1], sys.argv[2]
    for name, db in CUTS.items():
        samples, rate, channels, bits = decode(os.path.join(source, name + ".mp3"))
        samples *= gain(db)
        if name == "victory":
            fade = int(0.04 * rate)
            samples[-fade:] *= np.linspace(1, 0, fade)[:, None]
        encode(samples, rate, channels, bits, os.path.join(out, name + ".mp3"))
    samples, rate, channels, bits = decode(os.path.join(source, "checkmate-horn.mp3"))
    encode(horn(samples, rate), rate, channels, bits, os.path.join(out, "checkmate-horn.mp3"))
    samples, rate, channels, bits = decode(os.path.join(source, "music-home.mp3"))
    encode(home_music(samples, rate), rate, channels, bits, os.path.join(out, "music-home.mp3"))


if __name__ == "__main__":
    main()
