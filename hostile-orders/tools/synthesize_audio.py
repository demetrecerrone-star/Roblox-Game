"""Render the original Hostile Orders sounds. Requires Python and ffmpeg."""

import math
import random
import struct
import subprocess
import tempfile
import wave
from pathlib import Path


RATE = 32_000
TAU = math.tau
OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "audio"


def tone(frequency, time):
    return math.sin(TAU * frequency * time)


def attack_decay(time, attack, decay):
    if time < 0:
        return 0
    return min(1, time / attack) * math.exp(-time / decay)


def render_effect(duration, seed, signal):
    rng = random.Random(seed)
    filtered_noise = 0
    result = []
    for frame in range(round(duration * RATE)):
        at = frame / RATE
        noise = rng.uniform(-1, 1)
        filtered_noise += 0.14 * (noise - filtered_noise)
        result.append(signal(at, noise, filtered_noise))
    return result


def shot(time, noise, filtered, heavy=False):
    bass = 74 if heavy else 119
    crack = (noise - filtered) * attack_decay(time, 0.001, 0.025) * 0.65
    body = tone(bass, time) * attack_decay(time, 0.003, 0.057 if heavy else 0.034) * 0.62
    ring = tone(bass * 3.1, time) * attack_decay(time, 0.004, 0.032) * 0.13
    tail = filtered * attack_decay(time - 0.045, 0.018, 0.073) * 0.16
    return crack + body + ring + tail


def click(time, noise, filtered):
    taps = ((0, 990, 0.5), (0.105, 641, 0.32), (0.26, 402, 0.58))
    result = 0
    for offset, frequency, gain in taps:
        local_time = time - offset
        textured_tap = 0.38 * (noise - filtered) + 0.45 * tone(frequency, local_time)
        result += textured_tap * attack_decay(local_time, 0.004, 0.023) * gain
    return result


def hit(time, noise, _filtered):
    return (0.18 * noise + 0.64 * tone(790, time)) * attack_decay(time, 0.004, 0.039)


def cue(time, notes, step, decay):
    result = 0
    for index, frequency in enumerate(notes):
        local_time = time - index * step
        note = tone(frequency, local_time) + 0.22 * tone(frequency * 2, local_time)
        result += note * attack_decay(local_time, 0.016, decay)
    return result


def equipment(time, noise, filtered):
    shutter = (0.56 * filtered + 0.14 * noise) * attack_decay(time, 0.009, 0.086)
    sweep = tone(385 - 180 * time, time) * attack_decay(time, 0.015, 0.094) * 0.35
    return shutter + sweep


def staging_loop():
    # A four-bar motif over a low, slowly filtered pad.
    duration = 16
    beats = 2 / 3
    motif = (146.83, 174.61, 220.00, 196.00, 130.81, 155.56, 196.00, 174.61)
    bass_notes = (73.42, 65.41, 61.74, 65.41)
    result = []
    for frame in range(duration * RATE):
        at = frame / RATE
        beat = int(at / beats)
        pulse = at - beat * beats
        harmonic = motif[(beat // 2) % len(motif)]
        bass = bass_notes[(beat // 6) % len(bass_notes)]
        note = (tone(harmonic, pulse) + 0.18 * tone(harmonic * 2, pulse)) * attack_decay(pulse, 0.036, 0.18)
        pad = (tone(bass, at) + 0.42 * tone(bass * 1.5, at) + 0.15 * tone(bass * 2.01, at))
        swell = 0.62 + 0.22 * tone(0.29, at)
        edge = max(0, min(1, at / 0.16, (duration - at) / 0.22))
        result.append((0.23 * note + 0.31 * pad * swell) * edge)
    return result


def write_audio(name, samples, gain):
    peak = max(abs(value) for value in samples)
    trim = min(1, gain / max(0.001, peak)) * 32767
    last = len(samples) - 1
    pcm = bytearray(2 * len(samples))
    for frame, value in enumerate(samples):
        fade = min(1, (last - frame) / 100)
        struct.pack_into("<h", pcm, 2 * frame, round(value * trim * fade))
    with tempfile.TemporaryDirectory() as directory:
        wav = Path(directory) / f"{name}.wav"
        with wave.open(str(wav), "wb") as out:
            out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            out.writeframes(pcm)
        subprocess.run(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(wav), "-map_metadata", "-1",
             "-c:a", "libvorbis", "-q:a", "5", str(OUTPUT / f"{name}.ogg")],
            check=True,
        )


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    effects = (
        ("ho-shot", 0.23, shot, 0.79),
        ("ho-heavy", 0.32, lambda t, n, f: shot(t, n, f, heavy=True), 0.78),
        ("ho-reload", 0.43, click, 0.61),
        ("ho-hit", 0.14, hit, 0.62),
        ("ho-confirm", 0.54, lambda t, _n, _f: cue(t, (493.88, 587.33, 739.99), 0.082, 0.094), 0.69),
        ("ho-equipment", 0.4, equipment, 0.7),
        ("ho-round", 0.91, lambda t, _n, _f: cue(t, (185, 246.94, 369.99), 0.15, 0.19), 0.62),
    )
    for index, (name, duration, function, gain) in enumerate(effects):
        write_audio(name, render_effect(duration, 2026 + index, function), gain)
    write_audio("ho-staging", staging_loop(), 0.56)


if __name__ == "__main__":
    main()
