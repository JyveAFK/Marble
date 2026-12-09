#!/usr/bin/env python3
"""Generates every sound effect and the race music for Marble Roller (M3).

All sounds are synthesised here from scratch (sine partials, filtered noise, simple
envelopes), so they carry no third-party licence: they are released under CC0 together
with this script. Re-run it to rebuild the files after tweaking a recipe:

    python3 tools/audio/make_sounds.py          # needs numpy; ffmpeg for the .ogg music

Writes audio/sfx/*.wav (mono, 16-bit, 44.1 kHz) and audio/music/race_loop.ogg.
Loops (roll, music) are written so their end joins their start without a click; the
roll loop also carries a WAV 'smpl' loop chunk so Godot's importer detects the loop.
"""

import os
import struct
import subprocess
import sys
import wave

import numpy as np

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SFX_DIR = os.path.join(ROOT, "audio", "sfx")
MUSIC_DIR = os.path.join(ROOT, "audio", "music")
rng = np.random.default_rng(20261209)


# --- helpers -------------------------------------------------------------------------

def t_axis(seconds, sr=SR):
    return np.arange(int(seconds * sr)) / sr


def env_exp(n, decay_s, sr=SR):
    return np.exp(-np.arange(n) / sr / decay_s)


def fade(x, a_in=0.002, a_out=0.01, sr=SR):
    x = x.copy()
    ni, no = int(a_in * sr), int(a_out * sr)
    if ni:
        x[:ni] *= np.linspace(0, 1, ni)
    if no:
        x[-no:] *= np.linspace(1, 0, no)
    return x


def onepole_lp(x, cutoff, sr=SR):
    a = np.exp(-2 * np.pi * cutoff / sr)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def fft_band(x, lo, hi, sr=SR, tilt=0.0):
    """Band-pass by zeroing FFT bins (circular, so loops stay seamless)."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / sr)
    mask = ((f >= lo) & (f <= hi)).astype(float)
    if tilt:
        with np.errstate(divide="ignore"):
            mask *= np.where(f > 0, (np.maximum(f, 1) / lo) ** tilt, 0)
    return np.fft.irfft(spec * mask, len(x))


def partials(n, freqs_amps_decays, sr=SR):
    t = np.arange(n) / sr
    out = np.zeros(n)
    for f, a, d in freqs_amps_decays:
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 2 * np.pi)) * np.exp(-t / d)
    return out


def normalize(x, peak_db=-1.0):
    peak = np.max(np.abs(x)) or 1.0
    return x / peak * (10 ** (peak_db / 20))


def write_wav(name, x, loop=False, sr=SR):
    os.makedirs(SFX_DIR, exist_ok=True)
    path = os.path.join(SFX_DIR, name)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm)
    if loop:
        _add_smpl_loop(path, len(x))
    print("wrote", os.path.relpath(path, ROOT), f"{len(x) / sr:.2f}s")


def _add_smpl_loop(path, frames):
    """Appends a RIFF 'smpl' chunk with one forward loop over the whole file."""
    with open(path, "rb") as f:
        data = bytearray(f.read())
    smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
    smpl += struct.pack("<6I", 0, 0, 0, frames - 1, 0, 0)
    chunk = b"smpl" + struct.pack("<I", len(smpl)) + smpl
    data += chunk
    struct.pack_into("<I", data, 4, len(data) - 8)
    with open(path, "wb") as f:
        f.write(data)


# --- sound recipes ---------------------------------------------------------------------

def roll_loop():
    """Plastic marble rolling on a plastic channel: a soft band of rumble with a faint
    gritty texture. Seamless (built in the frequency domain over the whole loop)."""
    n = int(2.0 * SR)
    noise = rng.standard_normal(n)
    body = fft_band(noise, 90, 900, tilt=-0.8)
    grit = fft_band(rng.standard_normal(n), 1800, 5000) * 0.08
    # Slow wobble, a whole number of cycles so the loop joins.
    t = np.arange(n) / SR
    wob = 1.0 + 0.15 * np.sin(2 * np.pi * 3.0 * t) + 0.08 * np.sin(2 * np.pi * 7.5 * t + 1.0)
    return normalize((body + grit) * wob, -3.0)


def clack(variant):
    """Marble against marble: bright, very short, slightly glassy."""
    n = int(0.12 * SR)
    base = [2650, 2380, 2900][variant]
    x = partials(n, [(base, 1.0, 0.018), (base * 1.63, 0.7, 0.012),
                     (base * 2.41, 0.45, 0.008), (base * 3.9, 0.2, 0.005)])
    click = rng.standard_normal(n) * env_exp(n, 0.0015)
    return normalize(fade(x + 0.5 * fft_band(click, 3000, 12000), 0.0002, 0.01), -1.0)


def peg(variant):
    """Marble tapping a plastic peg: a woody plastic tick."""
    n = int(0.15 * SR)
    base = [1250, 1420][variant]
    x = partials(n, [(base, 1.0, 0.03), (base * 2.3, 0.5, 0.018), (base * 4.1, 0.2, 0.01)])
    click = fft_band(rng.standard_normal(n), 2000, 9000) * env_exp(n, 0.002)
    return normalize(fade(x + 0.6 * click, 0.0002, 0.01), -1.0)


def thud(variant):
    """Marble landing on / knocking the channel: low plastic thump."""
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    f0 = [170, 140][variant]
    f = f0 * (1 + 0.6 * np.exp(-t / 0.01))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.045)
    knock = partials(n, [(f0 * 4.3, 0.35, 0.02), (f0 * 7.1, 0.15, 0.012)])
    noise = fft_band(rng.standard_normal(n), 200, 3000) * env_exp(n, 0.006) * 0.5
    return normalize(fade(body + knock + noise, 0.0002, 0.02), -1.0)


def diverter():
    """Glancing off a diverter board: a dull knock with a little rattle."""
    n = int(0.16 * SR)
    x = partials(n, [(420, 1.0, 0.035), (960, 0.6, 0.02), (1730, 0.3, 0.012)])
    rattle = fft_band(rng.standard_normal(n), 800, 4000) * env_exp(n, 0.01) * 0.4
    return normalize(fade(x + rattle, 0.0002, 0.015), -1.0)


def switch_flip():
    """Toggle switch flipping over: two quick mechanical clicks."""
    n = int(0.16 * SR)
    out = np.zeros(n)
    for start, f, a in [(0, 3100, 1.0), (int(0.045 * SR), 2300, 0.8)]:
        m = n - start
        c = partials(m, [(f, 1.0, 0.008), (f * 1.8, 0.5, 0.005)])
        c += fft_band(rng.standard_normal(m), 2500, 10000) * env_exp(m, 0.0015) * 0.8
        out[start:] += a * c
    return normalize(fade(out, 0.0002, 0.01), -1.0)


def funnel_hit():
    """Marble bumping the funnel bowl: a resonant plastic 'bonk' that rings briefly."""
    n = int(0.45 * SR)
    x = partials(n, [(610, 1.0, 0.12), (1490, 0.55, 0.08), (2710, 0.35, 0.05), (4120, 0.15, 0.03)])
    click = fft_band(rng.standard_normal(n), 1500, 8000) * env_exp(n, 0.002) * 0.5
    return normalize(fade(x + click, 0.0002, 0.03), -2.0)


def beep(freq, seconds, harmonics=0.25):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * freq * t) + harmonics * np.sin(2 * np.pi * freq * 2 * t)
    x *= np.minimum(1, t / 0.005) * np.exp(-t / (seconds * 0.6))
    return normalize(fade(x, 0.003, 0.03), -3.0)


def go_cue():
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f in (880, 1108.73, 1318.5):
        x += np.sin(2 * np.pi * f * t) + 0.2 * np.sin(2 * np.pi * 2 * f * t)
    x *= np.minimum(1, t / 0.005) * np.exp(-t / 0.35)
    return normalize(fade(x, 0.003, 0.05), -2.0)


def bell():
    """Finish bell for the first marble over the line."""
    n = int(2.2 * SR)
    f = 784.0
    x = partials(n, [(f * 0.5, 0.5, 1.2), (f, 1.0, 0.9), (f * 1.19, 0.4, 0.7), (f * 1.5, 0.35, 0.6),
                     (f * 2.0, 0.45, 0.5), (f * 2.74, 0.25, 0.35), (f * 4.07, 0.12, 0.2)])
    click = fft_band(rng.standard_normal(n), 2000, 9000) * env_exp(n, 0.003) * 0.4
    return normalize(fade(x + click, 0.0005, 0.1), -2.0)


def chime():
    """Your marble crossed the line: a quick rising arpeggio."""
    notes = [523.25, 659.25, 783.99, 1046.5]
    step = int(0.09 * SR)
    n = step * len(notes) + int(0.8 * SR)
    out = np.zeros(n)
    for i, f in enumerate(notes):
        m = n - i * step
        out[i * step:] += partials(m, [(f, 1.0, 0.35), (f * 2, 0.3, 0.2), (f * 3, 0.1, 0.1)])
    return normalize(fade(out, 0.001, 0.08), -2.0)


def results_jingle():
    """Results screen: short two-chord resolve."""
    n = int(1.6 * SR)
    out = np.zeros(n)
    for start, chord in [(0, (392.0, 493.88, 587.33)), (int(0.28 * SR), (523.25, 659.25, 783.99))]:
        m = n - start
        for f in chord:
            out[start:] += partials(m, [(f, 0.6, 0.5), (f * 2, 0.15, 0.25)])
    return normalize(fade(out, 0.001, 0.1), -3.0)


# --- music -------------------------------------------------------------------------------

def race_music():
    """Light, bouncy 16-bar loop (A minor, 124 bpm): drums, bass, plucked arpeggio, pad.
    Each note's tail wraps round to the start, so the loop is seamless."""
    sr = 32000
    bpm = 124
    beat = 60 / bpm
    bars = 16
    n = int(round(bars * 4 * beat * sr))
    out = np.zeros(n)

    def add(start_s, sig, gain=1.0):
        s = int(round(start_s * sr)) % n
        idx = (np.arange(len(sig)) + s) % n
        np.add.at(out, idx, sig * gain)

    def note(freq, seconds, wave_kind="sine", decay=0.3, cutoff=None):
        m = int(seconds * sr)
        t = np.arange(m) / sr
        if wave_kind == "saw":
            sig = 2 * ((freq * t) % 1.0) - 1
        elif wave_kind == "square":
            sig = np.sign(np.sin(2 * np.pi * freq * t)) * 0.6
        elif wave_kind == "tri":
            sig = 2 * np.abs(2 * ((freq * t) % 1.0) - 1) - 1
        else:
            sig = np.sin(2 * np.pi * freq * t)
        if cutoff:
            sig = onepole_lp(sig, cutoff, sr)
        sig *= np.minimum(1, t / 0.004) * np.exp(-t / decay)
        return fade(sig, 0.001, 0.01, sr)

    def hz(midi):
        return 440.0 * 2 ** ((midi - 69) / 12)

    # Chords per bar (root midi, minor/major triad offsets).
    prog = [(57, (0, 3, 7)), (53, (0, 4, 7)), (48, (0, 4, 7)), (55, (0, 4, 7))] * 4
    kick_len = int(0.25 * sr)
    tk = np.arange(kick_len) / sr
    kick = np.sin(2 * np.pi * np.cumsum(50 + 110 * np.exp(-tk / 0.03)) / sr) * np.exp(-tk / 0.12)
    hat_len = int(0.05 * sr)
    hat = fft_band(rng.standard_normal(hat_len), 6000, 14000, sr) * env_exp(hat_len, 0.012, sr)
    snr_len = int(0.2 * sr)
    snare = (fft_band(rng.standard_normal(snr_len), 1200, 8000, sr) * env_exp(snr_len, 0.05, sr) * 0.7
             + np.sin(2 * np.pi * 190 * np.arange(snr_len) / sr) * env_exp(snr_len, 0.04, sr) * 0.5)

    arp_pattern = [0, 1, 2, 1, 2, 3, 2, 1]
    for bar, (root, triad) in enumerate(prog):
        b0 = bar * 4 * beat
        intro = bar < 2
        # Drums: kick on 1 and 3 (plus an "and of 4" push), snare 2 and 4, eighth hats.
        if not intro:
            for k in (0, 2, 3.5):
                add(b0 + k * beat, kick, 0.9)
            for s in (1, 3):
                add(b0 + s * beat, snare, 0.45)
        for e in range(8):
            add(b0 + e * beat / 2, hat, 0.22 if e % 2 else 0.12)
        # Bass: root eighths with an octave hop.
        for e in range(8):
            midi = root - 12 + (12 if e in (3, 7) else 0)
            add(b0 + e * beat / 2, note(hz(midi), beat / 2 * 0.95, "tri", 0.18), 0.5)
        # Pad: soft sawtooth chord through a low-pass, whole bar.
        for off in triad:
            add(b0, note(hz(root + off), 4 * beat, "saw", 2.5, cutoff=900), 0.07)
        # Arpeggio: sixteenths over the triad + octave, from bar 5 on.
        if bar >= 4:
            tones = [root + 12 + o for o in triad] + [root + 24]
            for s in range(16):
                midi = tones[arp_pattern[s % 8]]
                add(b0 + s * beat / 4, note(hz(midi), beat / 4 * 1.8, "square", 0.08, cutoff=3500), 0.11)
        # Lead: a little hook every other bar in the second half.
        if bar >= 8 and bar % 2 == 0:
            hook = [(0, 12), (0.75, 10), (1.5, 7), (2, 12), (3, 15)]
            for pos, off in hook:
                add(b0 + pos * beat, note(hz(root + off), beat * 0.7, "sine", 0.25), 0.18)

    out = normalize(out, -4.0)
    os.makedirs(MUSIC_DIR, exist_ok=True)
    tmp = os.path.join(MUSIC_DIR, "_race_loop.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((np.clip(out, -1, 1) * 32767).astype("<i2").tobytes())
    dst = os.path.join(MUSIC_DIR, "race_loop.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
    os.remove(tmp)
    print("wrote", os.path.relpath(dst, ROOT), f"{n / sr:.2f}s")


def main():
    write_wav("roll_loop.wav", roll_loop(), loop=True)
    for i in range(3):
        write_wav(f"clack_{i + 1}.wav", clack(i))
    for i in range(2):
        write_wav(f"peg_{i + 1}.wav", peg(i))
        write_wav(f"thud_{i + 1}.wav", thud(i))
    write_wav("diverter.wav", diverter())
    write_wav("switch_flip.wav", switch_flip())
    write_wav("funnel_hit.wav", funnel_hit())
    write_wav("countdown_beep.wav", beep(660, 0.25))
    write_wav("go.wav", go_cue())
    write_wav("finish_bell.wav", bell())
    write_wav("finish_chime.wav", chime())
    write_wav("results.wav", results_jingle())
    if "--no-music" not in sys.argv:
        race_music()


if __name__ == "__main__":
    main()
