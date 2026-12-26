#!/usr/bin/env python3
"""Synthesises the game's placeholder sound effects into assets/audio (stdlib only)."""
import math, random, struct, wave, pathlib
SR = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets/audio"
random.seed(7)

def save(name, s, peak=0.85):
    m = max(abs(x) for x in s) or 1.0
    fade = int(SR * 0.004)
    n = len(s)
    data = bytearray()
    for i, x in enumerate(s):
        g = min(1.0, (n - i) / fade)
        data += struct.pack("<h", int(max(-1, min(1, x / m * peak * g)) * 32767))
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(bytes(data))

def lowpass(s, fc):
    a = 1 - math.exp(-2 * math.pi * fc / SR); y = 0; o = []
    for x in s: y += a * (x - y); o.append(y)
    return o
def highpass(s, fc):
    return [x - y for x, y in zip(s, lowpass(s, fc))]
def noise(d): return [random.uniform(-1, 1) for _ in range(int(d * SR))]
def env(s, tau, attack=0.0005):
    return [x * min(1, i / SR / attack) * math.exp(-i / SR / tau) for i, x in enumerate(s)]
def sweep(d, f0, f1, tau, shape=math.sin):
    ph = 0; o = []
    for i in range(int(d * SR)):
        t = i / SR; f = f1 + (f0 - f1) * math.exp(-t / tau); ph += 2 * math.pi * f / SR; o.append(shape(ph))
    return o
def mix(*parts):
    n = max(len(p) + int(o * SR) for p, g, o in parts); r = [0.0] * n
    for p, g, o in parts:
        k = int(o * SR)
        for i, x in enumerate(p): r[i + k] += x * g
    return r
def clip(s, drive): return [math.tanh(x * drive) for x in s]

def gun(name, crack, body, thump, d, drive):
    s = mix((env(highpass(noise(d), 1800), crack), 1.0, 0),
            (env(lowpass(noise(d), 1500), body), 1.6, 0.001),
            (env(sweep(d, thump, 55, 0.02), body * 0.9), 1.1, 0),
            (env(sweep(d, 1900, 320, 0.018), 0.02), 0.3, 0),
            (env(lowpass(noise(d), 600), body * 2.4), 0.5, 0.012))
    save(name, clip(s, drive))
gun("smg_fire.wav", 0.014, 0.034, 230, 0.2, 2.0)
gun("pistol_fire.wav", 0.02, 0.055, 280, 0.32, 2.6)

def click(f, tau, d=0.06): return mix((env(sweep(d, f, f * 0.7, 0.01), tau), 0.6, 0), (env(highpass(noise(d), 2500), tau * 0.6), 0.7, 0))
save("dry_fire.wav", click(1500, 0.006), 0.5)
save("reload_out.wav", mix((click(700, 0.012), 1, 0), (click(1100, 0.01), 0.7, 0.07)), 0.6)
save("reload_in.wav", mix((click(520, 0.018), 1, 0), (click(1600, 0.008), 0.8, 0.11)), 0.7)
save("selector_move.wav", env(sweep(0.05, 1250, 1100, 0.02), 0.012), 0.35)
save("selector_confirm.wav", mix((env(sweep(0.08, 900, 900, 1), 0.02), 1, 0), (env(sweep(0.1, 1350, 1350, 1), 0.025), 1, 0.035)), 0.4)
save("hit_marker.wav", mix((env(sweep(0.06, 2300, 1700, 0.01), 0.012), 1, 0), (env(highpass(noise(0.03), 3000), 0.004), 0.5, 0)), 0.5)
save("hit_headshot.wav", mix((env(sweep(0.25, 2900, 2850, 0.05), 0.05), 1, 0), (env(sweep(0.25, 4350, 4300, 0.05), 0.03), 0.5, 0), (env(highpass(noise(0.03), 3000), 0.004), 0.6, 0)), 0.6)
save("kill.wav", mix((env(sweep(0.2, 880, 880, 1), 0.05), 1, 0), (env(sweep(0.3, 1320, 1320, 1), 0.07), 1, 0.06)), 0.5)
save("hurt.wav", clip(mix((env(lowpass(noise(0.18), 900), 0.035), 1.5, 0), (env(sweep(0.18, 170, 70, 0.03), 0.05), 1, 0)), 1.6), 0.7)
save("impact.wav", mix((env(highpass(noise(0.1), 1400), 0.012), 1, 0), (env(sweep(0.1, 900, 300, 0.01), 0.015), 0.5, 0)), 0.6)
save("death.wav", mix((env(sweep(0.5, 620, 70, 0.12, lambda p: math.copysign(0.5, math.sin(p)) + 0.5 * math.sin(p)), 0.16), 0.6, 0), (env(lowpass(noise(0.4), 1200), 0.08), 1, 0)), 0.7)
def swing(d, peak_t):
    n = noise(d); y = b = 0; o = []
    for i, x in enumerate(n):
        t = i / SR; e = math.exp(-((t - peak_t) / 0.045) ** 2); f = 500 + 3200 * e
        w = 2 * math.sin(math.pi * f / SR); b += w * y; h = x - b - 0.7 * y; y += w * h; o.append(y * e)
    return o
save("katana_swing.wav", swing(0.26, 0.09), 0.6)
save("katana_hit.wav", mix((env(highpass(noise(0.2), 1000), 0.02), 1, 0), (env(sweep(0.35, 3100, 3050, 1), 0.07), 0.35, 0), (env(sweep(0.2, 240, 80, 0.03), 0.05), 1, 0)), 0.8)
save("katana_wall.wav", mix((env(sweep(0.35, 3700, 3650, 1), 0.06), 0.6, 0), (env(sweep(0.35, 5210, 5200, 1), 0.04), 0.4, 0), (env(highpass(noise(0.05), 2500), 0.008), 0.8, 0)), 0.5)
save("respawn.wav", mix(*[(env(sweep(0.3, f, f, 1), 0.09, 0.01), 0.6, i * 0.05) for i, f in enumerate((440, 660, 990))]), 0.4)
