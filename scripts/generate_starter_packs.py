#!/usr/bin/env python3
"""Generate clean, royalty-free starter WAV kits, loops, and catalog.json for Dr Audio."""

import json
import math
import os
import random
import struct
import wave

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def write_wav_stereo(path: str, left: list[float], right: list[float], sr: int = SR) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        frames = bytearray()
        for l, r in zip(left, right):
            il = max(-32767, min(32767, int(round(max(-1.0, min(1.0, l)) * 32767.0))))
            ir = max(-32767, min(32767, int(round(max(-1.0, min(1.0, r)) * 32767.0))))
            frames += struct.pack("<hh", il, ir)
        wf.writeframes(bytes(frames))


def synth_kick(dur=0.35, base_f=48.0, punch=135.0):
    n = int(dur * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = base_f + punch * math.exp(-t * 28.0)
        phase += f / SR
        s = math.tanh(math.sin(2 * math.pi * phase) * 1.5) * math.exp(-t * 9.5)
        out.append(s * 0.85)
    return out


def synth_snare(dur=0.25, tone_f=185.0, seed=1):
    rng = random.Random(seed)
    n = int(dur * SR)
    out = []
    prev = 0.0
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        hp = noise - 0.6 * prev
        prev = noise
        body = math.sin(2 * math.pi * tone_f * t) * math.exp(-t * 18.0)
        s = 0.45 * body + 0.65 * hp * math.exp(-t * 14.0)
        out.append(s * 0.75)
    return out


def synth_hat(dur=0.14, decay=48.0, seed=2):
    rng = random.Random(seed)
    n = int(dur * SR)
    out = []
    prev = 0.0
    for i in range(n):
        t = i / SR
        noise = rng.uniform(-1.0, 1.0)
        hp = noise - 0.88 * prev
        prev = noise
        out.append(hp * math.exp(-t * decay) * 0.55)
    return out


def synth_808(freq=49.0, dur=0.65):
    n = int(dur * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = freq + 65.0 * math.exp(-t * 36.0)
        phase += f / SR
        s = math.tanh(math.sin(2 * math.pi * phase) * 1.7) * math.exp(-t * 3.6)
        out.append(s * 0.8)
    return out


def midi_to_freq(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def overlay(dest_l, dest_r, sample, start_idx, gain=1.0, pan=0.0):
    gl = gain * math.cos((pan + 1.0) * math.pi * 0.25)
    gr = gain * math.sin((pan + 1.0) * math.pi * 0.25)
    for i, s in enumerate(sample):
        idx = start_idx + i
        if 0 <= idx < len(dest_l):
            dest_l[idx] += s * gl
            dest_r[idx] += s * gr


def render_drum_loop(bpm: int, bars: int, kick_steps, snare_steps, hat_steps):
    step_sec = (60.0 / bpm) / 4.0
    total = int(bars * 16 * step_sec * SR)
    l = [0.0] * total
    r = [0.0] * total
    k = synth_kick()
    sn = synth_snare()
    ht = synth_hat()
    for b in range(bars):
        for s in range(16):
            idx = int((b * 16 + s) * step_sec * SR)
            if s in kick_steps:
                overlay(l, r, k, idx, 0.9, 0.0)
            if s in snare_steps:
                overlay(l, r, sn, idx, 0.75, 0.05)
            if s in hat_steps:
                overlay(l, r, ht, idx, 0.5, -0.15)
    return [math.tanh(x) for x in l], [math.tanh(x) for x in r]


def render_chord_loop(bpm: int, chords: list[list[int]], warm=False):
    bar_sec = (60.0 / bpm) * 4.0
    total = int(len(chords) * bar_sec * SR)
    l = [0.0] * total
    r = [0.0] * total
    bar_frames = int(bar_sec * SR)
    for b, notes in enumerate(chords):
        start = b * bar_frames
        for idx_n, m in enumerate(notes):
            f = midi_to_freq(m)
            pan = -0.25 + 0.5 * (idx_n / max(1, len(notes) - 1))
            gl = math.cos((pan + 1.0) * math.pi * 0.25)
            gr = math.sin((pan + 1.0) * math.pi * 0.25)
            for i in range(bar_frames):
                t = i / SR
                env = min(1.0, t / 0.03) * min(1.0, (bar_sec - t) / 0.05) * math.exp(-t * (1.2 if warm else 0.7))
                wave_val = 0.65 * math.sin(2 * math.pi * f * t) + 0.25 * math.sin(4 * math.pi * f * t)
                pos = start + i
                if pos < total:
                    l[pos] += wave_val * env * 0.22 * gl
                    r[pos] += wave_val * env * 0.22 * gr
    return l, r


def render_bass_loop(bpm: int, roots: list[int]):
    bar_sec = (60.0 / bpm) * 4.0
    total = int(len(roots) * bar_sec * SR)
    l = [0.0] * total
    r = [0.0] * total
    bar_frames = int(bar_sec * SR)
    for b, m in enumerate(roots):
        f = midi_to_freq(m)
        s808 = synth_808(f, dur=min(0.9, bar_sec * 0.85))
        overlay(l, r, s808, b * bar_frames, 0.85, 0.0)
        overlay(l, r, s808, b * bar_frames + int(bar_frames * 0.625), 0.7, 0.0)
    return l, r


def main():
    catalog = {"kits": [], "sounds": [], "looperPacks": []}

    # 1. Drum Kits
    kits = [
        ("trap_808", "Trap 808 Kit", 46.0, 140.0),
        ("lofi_boom", "Lo-Fi Boom Bap", 54.0, 110.0),
        ("house_club", "Club House Kit", 50.0, 150.0),
    ]
    for kit_id, kit_name, kf, kp in kits:
        kit_dir = os.path.join(ROOT, "assets", "kits", kit_id)
        parts = {
            "kick": synth_kick(0.35, kf, kp),
            "snare": synth_snare(0.24, 185.0, seed=len(kit_id)),
            "closed_hat": synth_hat(0.11, 55.0, seed=3),
            "open_hat": synth_hat(0.32, 12.0, seed=4),
            "bass_808": synth_808(kf, 0.65),
        }
        files = {}
        for pname, buf in parts.items():
            rel = f"kits/{kit_id}/{pname}.wav"
            write_wav_stereo(os.path.join(ROOT, "assets", rel), buf, buf)
            files[pname] = rel
        catalog["kits"].append({"id": kit_id, "name": kit_name, "samples": files})

    # 2. Sounds Library Loops & One-Shots
    sound_defs = [
        ("trap_drums_120", "Midnight Trap Beat", "Drums", 120, "C Min",
         lambda: render_drum_loop(120, 2, [0, 6, 10], [4, 12], [0, 2, 4, 6, 8, 9, 10, 12, 14])),
        ("lofi_drums_90", "Dusty Boom Bap", "Drums", 90, "F Min",
         lambda: render_drum_loop(90, 2, [0, 7, 10], [4, 12], [0, 2, 4, 6, 8, 10, 12, 14])),
        ("house_drums_124", "Four-on-the-Floor", "Drums", 124, "A Min",
         lambda: render_drum_loop(124, 2, [0, 4, 8, 12], [4, 12], [2, 6, 10, 14])),
        ("chords_cmin_120", "Neon Pad Chords", "Synth", 120, "C Min",
         lambda: render_chord_loop(120, [[60, 63, 67], [56, 60, 63]], warm=True)),
        ("chords_fmin_90", "Warm Rhodes Loop", "Keys", 90, "F Min",
         lambda: render_chord_loop(90, [[53, 56, 60, 63], [58, 61, 65, 68]], warm=True)),
        ("bass_808_cmin_120", "Heavy 808 Glide", "Bass", 120, "C Min",
         lambda: render_bass_loop(120, [36, 32])),
    ]
    for sid, name, cat, bpm, key, fn in sound_defs:
        l, r = fn()
        rel = f"sounds/{sid}.wav"
        write_wav_stereo(os.path.join(ROOT, "assets", rel), l, r)
        catalog["sounds"].append({
            "id": sid, "name": name, "category": cat,
            "bpm": bpm, "key": key, "file": rel,
            "durationSec": round(len(l) / SR, 2),
        })

    # 3. Looper Packs (4x4 = 16 pads each)
    looper_specs = [
        ("midnight_trap", "Midnight Trap", 120, "C Min",
         [[60, 63, 67], [56, 60, 63]], [36, 32]),
        ("sunny_lofi", "Sunny Lo-Fi", 90, "F Min",
         [[53, 56, 60], [58, 61, 65]], [41, 34]),
    ]
    for pid, pname, bpm, key, chords, bass_roots in looper_specs:
        pads = []
        cols = ["Drums", "Bass", "Chords", "Melody"]
        for row in range(4):
            for col_idx, col_name in enumerate(cols):
                pad_id = f"{pid}_r{row}_c{col_idx}"
                if col_idx == 0:
                    l, r = render_drum_loop(bpm, 2, [0, 6 + (row % 2), 10], [4, 12], list(range(0, 16, 2 if row < 2 else 1)))
                elif col_idx == 1:
                    shifted = [n + (row if row < 2 else 0) for n in bass_roots]
                    l, r = render_bass_loop(bpm, shifted)
                elif col_idx == 2:
                    shifted_c = [[n + (12 if row % 2 == 1 else 0) for n in c] for c in chords]
                    l, r = render_chord_loop(bpm, shifted_c, warm=(row < 2))
                else:
                    mel = [[c[row % len(c)] + 12] for c in chords]
                    l, r = render_chord_loop(bpm, mel, warm=False)
                rel = f"looper/{pid}/{pad_id}.wav"
                write_wav_stereo(os.path.join(ROOT, "assets", rel), l, r)
                pads.append({
                    "id": pad_id, "name": f"{col_name} {row + 1}",
                    "column": col_name, "row": row, "col": col_idx, "file": rel
                })
        catalog["looperPacks"].append({
            "id": pid, "name": pname, "bpm": bpm, "key": key, "pads": pads
        })

    catalog_path = os.path.join(ROOT, "assets", "sounds", "catalog.json")
    with open(catalog_path, "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2)
    print(f"Generated starter assets and wrote {catalog_path}")


if __name__ == "__main__":
    main()
