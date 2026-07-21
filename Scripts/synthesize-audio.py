#!/usr/bin/env python3
"""Deterministically synthesize Tetherstrike's original score and effects.

Only mathematical oscillators and seeded procedural noise are used. No samples,
soundfonts, MIDI files, or third-party audio material are read by this script.
"""
from array import array
import math
from pathlib import Path
import random
import wave

RATE = 44_100
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "Resources" / "Audio"
OUTPUT.mkdir(parents=True, exist_ok=True)


def midi(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def write(name, samples):
    peak = max(1.0, max(abs(value) for value in samples))
    gain = 0.88 / peak
    pcm = array("h")
    for value in samples:
        sample = int(max(-1, min(1, value * gain)) * 32767)
        pcm.extend((sample, sample))
    with wave.open(str(OUTPUT / f"{name}.wav"), "wb") as handle:
        handle.setnchannels(2)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(pcm.tobytes())


def score(name, bpm, root, scale, motif, progression, bars=8, intensity=1.0):
    beat_seconds = 60 / bpm
    duration = bars * 4 * beat_seconds
    total = int(duration * RATE)
    samples = array("f")
    for index in range(total):
        time = index / RATE
        beat = time / beat_seconds
        eighth = int(beat * 2)
        fraction = (beat * 2) % 1
        bar = int(beat // 4)
        degree = motif[eighth % len(motif)]
        lead = midi(root + scale[degree % len(scale)] + (12 if degree >= len(scale) else 0))
        chord_root = midi(root - 12 + progression[bar % len(progression)])
        note_env = min(1, fraction * 16) * math.exp(-fraction * (3.8 - intensity))
        lead_wave = math.sin(2 * math.pi * lead * time) + 0.24 * math.sin(2 * math.pi * lead * 2 * time)
        bass = math.sin(2 * math.pi * chord_root * time) * (0.34 + intensity * 0.08)
        pad = (math.sin(2 * math.pi * chord_root / 2 * time) + math.sin(2 * math.pi * chord_root * 1.5 * time)) * 0.09
        quarter = beat % 1
        kick = math.sin(2 * math.pi * (72 - quarter * 34) * time) * math.exp(-quarter * 12) * 0.32 * intensity
        eighth_fraction = (beat * 2) % 1
        hat = math.sin(2 * math.pi * 6_900 * time + math.sin(time * 137)) * math.exp(-eighth_fraction * 24) * 0.035 * intensity
        value = lead_wave * note_env * 0.19 + bass + pad + kick + hat
        edge = min(1, time / 0.025, (duration - time) / 0.025)
        samples.append(value * max(0, edge))
    write(name, samples)


def effect(name, duration, generator):
    rng = random.Random(f"tetherstrike:{name}")
    values = array("f")
    for index in range(int(duration * RATE)):
        time = index / RATE
        values.append(generator(time, duration, rng))
    write(name, values)


minor = [0, 2, 3, 5, 7, 8, 10]
bright = [0, 2, 4, 7, 9, 11]
score("title-loop", 92, 45, minor, [0, 2, 4, 6, 4, 2, 1, 5], [0, 5, 3, 6], bars=8, intensity=0.55)
score("combat-one", 124, 48, minor, [0, 2, 3, 5, 1, 4, 6, 2], [0, 3, 5, 2], intensity=0.9)
score("combat-two", 132, 50, minor, [0, 4, 2, 6, 3, 1, 5, 2], [0, 5, 1, 6], intensity=1.0)
score("combat-three", 140, 43, minor, [0, 3, 6, 2, 5, 1, 4, 6], [0, 2, 6, 3], intensity=1.08)
score("boss-one", 148, 41, minor, [0, 6, 3, 5, 2, 4, 1, 6], [0, 1, 6, 2], intensity=1.25)
score("boss-two", 156, 38, minor, [0, 3, 6, 5, 1, 4, 2, 6], [0, 6, 1, 5], intensity=1.4)
score("ending-cue", 84, 48, bright, [0, 2, 4, 5, 4, 2, 1, 3], [0, 4, 2, 5], bars=6, intensity=0.42)

for tier in range(1, 5):
    effect(f"primary-{tier}", 0.10 + tier * 0.012, lambda t, d, r, n=tier: (math.sin(2*math.pi*(520+n*115+t*900)*t) + .24*math.sin(2*math.pi*(1040+n*80)*t))*math.exp(-t*(26-n*2)))
effect("missile", .42, lambda t,d,r: (math.sin(2*math.pi*(180+t*520)*t)*.6 + (r.random()*2-1)*.16)*math.exp(-t*5))
effect("bomb", .75, lambda t,d,r: ((r.random()*2-1)*.7 + math.sin(2*math.pi*(65-t*28)*t)*.8)*math.exp(-t*3.8))
effect("claw-extend", .34, lambda t,d,r: (math.sin(2*math.pi*(260+t*1_100)*t)+.25*math.sin(2*math.pi*80*t))*math.exp(-t*5))
effect("claw-capture", .28, lambda t,d,r: sum(math.sin(2*math.pi*midi(n)*t) for n in (72,76,79))*.25*math.exp(-t*4))
for kind, note in (("weapon",79),("missile",74),("bomb",67),("shield",72)):
    effect(f"pickup-{kind}", .32, lambda t,d,r,n=note: (math.sin(2*math.pi*midi(n)*t)+.55*math.sin(2*math.pi*midi(n+7)*t))*math.exp(-t*4))
effect("shield-hit", .26, lambda t,d,r: (math.sin(2*math.pi*(1600-t*900)*t)*.55+(r.random()*2-1)*.28)*math.exp(-t*9))
effect("shield-recharge", .65, lambda t,d,r: math.sin(2*math.pi*(220+t*660)*t)*(.35+.3*math.sin(2*math.pi*8*t))*math.exp(-t*2))
effect("explosion", .48, lambda t,d,r: ((r.random()*2-1)*.72+math.sin(2*math.pi*(92-t*55)*t)*.65)*math.exp(-t*7))
effect("player-destroyed", 1.05, lambda t,d,r: ((r.random()*2-1)*.62+math.sin(2*math.pi*(180-t*120)*t)*.75)*math.exp(-t*3.2))
effect("alert", .48, lambda t,d,r: math.sin(2*math.pi*(880 if int(t*8)%2==0 else 660)*t)*math.exp(-t*2.2))
effect("menu-move", .08, lambda t,d,r: math.sin(2*math.pi*760*t)*math.exp(-t*35))
effect("menu-select", .18, lambda t,d,r: (math.sin(2*math.pi*620*t)+.5*math.sin(2*math.pi*930*t))*math.exp(-t*16))
print(f"Synthesized {len(list(OUTPUT.glob('*.wav')))} original audio files in {OUTPUT}")
