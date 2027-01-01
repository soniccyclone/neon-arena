#!/usr/bin/env python3
"""Synthesises the game's sound effects, round-robin stream resources and INDEX.md (needs numpy).

Deterministic: every file is seeded from its own name. Everything is original synthesis.
Run from anywhere:  python3 tools/gen_audio.py
"""
import pathlib, struct, zlib
import numpy as np

SR = 44100
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/audio"
INDEX = []  # (category, name, purpose, samples, peak_db, loop)
RNG = np.random.default_rng(0)


def seed(name):
    global RNG
    RNG = np.random.default_rng(zlib.crc32(name.encode()))


# --- building blocks -----------------------------------------------------------------------------

def n_of(sec):
    return int(round(sec * SR))


def t_of(sec):
    return np.arange(n_of(sec)) / SR


def noise(sec):
    return RNG.uniform(-1.0, 1.0, n_of(sec))


def env(sec, tau, attack=0.0006):
    t = t_of(sec)
    return np.minimum(1.0, t / attack) * np.exp(-t / tau)


def bump(sec, centre, width):
    return np.exp(-((t_of(sec) - centre) / width) ** 2)


def biquad(x, kind, f, q=0.707):
    """RBJ filter; `f` may be an array (per sample cutoff)."""
    f = np.broadcast_to(np.clip(np.asarray(f, float), 20.0, SR * 0.45), x.shape)
    w = 2 * np.pi * f / SR
    cw, al = np.cos(w), np.sin(w) / (2 * q)
    if kind == "lp":
        b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
    elif kind == "hp":
        b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
    else:  # bp
        b0, b1, b2 = al, 0 * cw, -al
    a0 = 1 + al
    c = [(v / a0).tolist() for v in (b0, b1, b2, -2 * cw, 1 - al)]
    y = [0.0] * len(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, s in enumerate(x.tolist()):
        o = c[0][i] * s + c[1][i] * x1 + c[2][i] * x2 - c[3][i] * y1 - c[4][i] * y2
        y[i] = o
        x2, x1, y2, y1 = x1, s, y1, o
    return np.array(y)


def lp(x, f, q=0.707): return biquad(x, "lp", f, q)
def hp(x, f, q=0.707): return biquad(x, "hp", f, q)
def bp(x, f, q=1.0): return biquad(x, "bp", f, q)


def osc(freq, shape="sine"):
    ph = 2 * np.pi * np.cumsum(freq) / SR
    s = np.sin(ph)
    if shape == "square":
        return np.tanh(s * 4)
    if shape == "saw":
        return sum(np.sin(ph * k) / k for k in range(1, 9)) * 0.6
    return s


def sweep(sec, f0, f1, tau, shape="sine"):
    return osc(f1 + (f0 - f1) * np.exp(-t_of(sec) / tau), shape)


def tone(sec, f, shape="sine"):
    return osc(np.full(n_of(sec), float(f)), shape)


def mix(*parts):
    """parts: (signal, gain, offset seconds)."""
    n = max(len(p) + n_of(o) for p, g, o in parts)
    r = np.zeros(n)
    for p, g, o in parts:
        k = n_of(o)
        r[k:k + len(p)] += p * g
    return r


def sat(x, drive):
    x = x / (np.max(np.abs(x)) or 1.0)
    return np.tanh(x * drive) / np.tanh(drive)


def comb(x, delay, gain):
    d = max(1, n_of(delay))
    y = x.copy()
    for i in range(d, len(y), d):
        end = min(i + d, len(y))
        y[i:end] += gain * y[i - d:end - d]
    return y


def room(x, tail, wet, decay=0.55, damp=3500.0):
    """Short outdoor-ish reverb: parallel combs, darkened, added under the dry signal."""
    x = np.concatenate([x, np.zeros(n_of(tail))])
    w = sum(comb(x, d, decay) for d in (0.0297, 0.0371, 0.0411, 0.0533)) - 4 * x
    after = np.maximum(0, np.arange(len(x)) / SR - 0.02)
    return x + lp(w, damp) * np.exp(-after / (tail * 0.45)) * wet


# --- output --------------------------------------------------------------------------------------

def write(path, data, loop):
    channels = 1 if data.ndim == 1 else data.shape[1]
    pcm = np.clip(np.round(data * 32767), -32767, 32767).astype("<i2").tobytes()
    chunks = b"fmt " + struct.pack("<IHHIIHH", 16, 1, channels, SR, SR * channels * 2, channels * 2, 16)
    chunks += b"data" + struct.pack("<I", len(pcm)) + pcm
    if loop:  # Godot's importer ("detect from WAV") reads this as a forward loop.
        smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, len(data) - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(smpl)) + smpl
    path.write_bytes(b"RIFF" + struct.pack("<I", len(chunks) + 4) + b"WAVE" + chunks)


def save(category, name, x, purpose, peak_db=-1.5, loop=False):
    x = np.asarray(x, float)
    if not loop:
        x = hp(x, 30.0) if x.ndim == 1 else x
        fade = min(n_of(0.008), len(x) // 4)
        x[-fade:] *= np.linspace(1, 0, fade)
        x[:8] *= np.linspace(0, 1, 8)
    x = x / (np.max(np.abs(x)) or 1.0) * 10 ** (peak_db / 20)
    write(OUT / f"{name}.wav", x, loop)
    INDEX.append((category, name, purpose, x, peak_db, loop))


def single(category, name, purpose, make, peak_db=-1.5):
    seed(name)
    save(category, name, make(), purpose, peak_db)


def variants(category, base, count, purpose, make, peak_db=-1.5):
    for i in range(1, count + 1):
        single(category, f"{base}_{i}", f"{purpose} (variant {i}/{count})", lambda: make(i), peak_db)
    lines = [f'[gd_resource type="AudioStreamRandomizer" load_steps={count + 1} format=3]', ""]
    lines += [f'[ext_resource type="AudioStream" path="res://assets/audio/{base}_{i}.wav" id="{i}"]'
              for i in range(1, count + 1)]
    lines += ["", "[resource]", "playback_mode = 0", f"streams_count = {count}"]
    for i in range(count):
        lines += [f'stream_{i}/stream = ExtResource("{i + 1}")', f"stream_{i}/weight = 1.0"]
    (OUT / "streams" / f"{base}.tres").write_text("\n".join(lines) + "\n")


# --- weapons -------------------------------------------------------------------------------------

def shot(dur, crack_tau, body_tau, thump, zap, drive, tail):
    k = RNG.uniform(0.92, 1.08)
    x = mix((hp(noise(dur), 2200 * k) * env(dur, crack_tau), 1.0, 0),
            (bp(noise(dur), 1100 * k, 0.7) * env(dur, body_tau), 2.2, 0.001),
            (sweep(dur, thump * k, 52, 0.022) * env(dur, body_tau * 1.1), 1.3, 0),
            (sweep(dur, zap * k, 240, 0.016, "square") * env(dur, 0.016), 0.28, 0),
            (lp(noise(dur), 700) * env(dur, body_tau * 2.2), 0.7, 0.008))
    return room(sat(x, drive), tail, 0.09, 0.5)


def far_shot(dur, body_tau):
    x = mix((lp(noise(dur), 900) * env(dur, body_tau, 0.004), 1.0, 0),
            (sweep(dur, 150, 48, 0.05) * env(dur, body_tau), 0.8, 0),
            (lp(noise(dur), 500) * env(dur, body_tau * 1.5, 0.01), 0.6, RNG.uniform(0.09, 0.14)))
    return lp(room(x, 0.45, 0.22, 0.62, 1200), 1500)


def clack(f, tau=0.012, ring=0.0):
    d = 0.09
    x = mix((bp(noise(d), f * RNG.uniform(0.95, 1.05), 3.0) * env(d, tau), 2.0, 0),
            (hp(noise(d), 3500) * env(d, tau * 0.35), 0.5, 0),
            (sweep(d, f * 0.45, f * 0.3, 0.01) * env(d, tau * 1.3), 0.6, 0))
    if ring:
        x += tone(d, f * 2.31) * env(d, 0.035) * ring
    return x


def slide(dur, f0, f1):
    return bp(noise(dur), np.linspace(f0, f1, n_of(dur)), 2.0) * bump(dur, dur * 0.5, dur * 0.3)


def charge(dur, f0, f1):
    """Little sci-fi power whine."""
    f = np.linspace(f0, f1, n_of(dur))
    return (osc(f) + 0.4 * osc(f * 2.01)) * bump(dur, dur * 0.65, dur * 0.28)


def weapons():
    variants("weapons", "smg_fire", 4, "Machine gun shot",
             lambda i: shot(0.16, 0.008, 0.028, 250, 3600, 2.6, 0.12), -1.0)
    variants("weapons", "pistol_fire", 3, "Pistol shot",
             lambda i: shot(0.26, 0.016, 0.046, 310, 4200, 3.4, 0.2), -0.8)
    variants("weapons", "smg_far", 2, "Distant machine gun", lambda i: far_shot(0.3, 0.05), -4.0)
    variants("weapons", "pistol_far", 2, "Distant pistol", lambda i: far_shot(0.4, 0.075), -3.0)
    # A sharper crack, a longer body and a rolling tail. Heavier than anything else on the map.
    variants("weapons", "sniper_fire", 3, "Sniper rifle shot",
             lambda i: room(mix((shot(0.5, 0.02, 0.09, 230, 5200, 4.2, 0.5), 1.0, 0),
                                (sweep(0.5, 120, 34, 0.06) * env(0.5, 0.13, 0.002), 0.7, 0),
                                (lp(noise(0.5), 420) * env(0.5, 0.16, 0.02), 0.9, 0.05)), 0.5, 0.12, 0.62, 2200), -0.6)
    variants("weapons", "sniper_far", 2, "Distant sniper rifle", lambda i: far_shot(0.7, 0.14), -1.5)
    single("weapons", "sniper_bolt", "Sniper bolt opened, pulled back and closed",
           lambda: mix((clack(1250, 0.012), 0.8, 0), (slide(0.13, 1200, 2600), 1.2, 0.05), (clack(820, 0.016), 0.9, 0.17),
                       (slide(0.12, 2600, 1100), 1.1, 0.25), (clack(980, 0.02, 0.15), 1.3, 0.37)), -4.0)
    single("weapons", "sniper_reload_out", "Sniper magazine released",
           lambda: mix((clack(700, 0.016), 1.1, 0), (slide(0.2, 1800, 500), 1.6, 0.05), (charge(0.24, 700, 200), 0.12, 0.02)), -4.0)
    single("weapons", "sniper_reload_in", "Sniper magazine seated",
           lambda: mix((slide(0.15, 500, 1500), 1.2, 0), (clack(400, 0.028), 1.6, 0.14), (clack(1200), 0.5, 0.155)), -3.0)
    single("weapons", "sniper_reload_finish", "Sniper bolt closed and charged",
           lambda: mix((slide(0.12, 2600, 1100), 1.1, 0), (clack(900, 0.022, 0.2), 1.3, 0.12), (charge(0.3, 180, 1100), 0.24, 0.06)), -3.0)
    single("weapons", "sniper_draw", "Sniper rifle drawn",
           lambda: mix((slide(0.26, 400, 1500), 1.4, 0), (clack(560, 0.022), 1.1, 0.23), (charge(0.3, 140, 700), 0.22, 0.05)), -5.0)
    # Volt rifle: electric where the others are powder. A crack like a spark gap, a buzz that breaks up, and little rumble.
    def crackle(dur, density, tau):
        gate = RNG.uniform(0, 1, n_of(dur)) > 1.0 - density
        return hp(lp(noise(dur) * gate, 9000), 1800) * env(dur, tau, 0.002)

    def bolt_crack(i):
        d = 0.55
        k = RNG.uniform(0.95, 1.05)
        buzz = osc(np.full(n_of(d), 118.0 * k), "saw") * (0.55 + 0.45 * np.sign(lp(noise(d), 90)))
        x = mix((hp(noise(d), 3000) * env(d, 0.011), 1.5, 0), (hp(noise(d), 2500) * env(d, 0.008), 1.0, 0.021 + 0.004 * i),
                (sweep(d, 6200 * k, 420, 0.022, "saw") * env(d, 0.035), 0.8, 0), (bp(noise(d), 1700 * k, 0.8) * env(d, 0.05), 1.8, 0.002),
                (sweep(d, 260, 60, 0.03) * env(d, 0.075), 1.1, 0), (hp(buzz, 500) * env(d, 0.11, 0.004), 0.55, 0.01),
                (crackle(d, 0.02, 0.16), 2.4, 0.04))
        return room(sat(x, 3.4), 0.45, 0.1, 0.58, 4200)
    variants("weapons", "volt_fire", 3, "Volt rifle shot: a sharp electric crack", bolt_crack, -0.7)
    variants("weapons", "volt_far", 2, "Distant volt rifle",
             lambda i: lp(mix((far_shot(0.6, 0.1), 1.0, 0), (sweep(0.4, 2400, 300, 0.05, "saw") * env(0.4, 0.07), 0.5, 0),
                              (crackle(0.5, 0.03, 0.15), 1.2, 0.03)), 2400), -2.0)
    single("weapons", "volt_latch", "Volt rifle rack unlocked for a reload",
           lambda: mix((clack(1500, 0.01), 1.0, 0), (clack(900, 0.012), 0.6, 0.04)), -9.0)
    single("weapons", "volt_cell_out", "Burnt-out power cell punched out of the rack",
           lambda: mix((clack(430, 0.026), 1.5, 0), (sweep(0.16, 420, 1300, 0.05) * env(0.16, 0.035), 0.5, 0.004),
                       (slide(0.09, 900, 2600), 1.1, 0.01), (crackle(0.16, 0.06, 0.05), 1.6, 0.01)), -4.0)
    single("weapons", "volt_cell_in", "Fresh power cell slammed in, its charge rising",
           lambda: mix((clack(330, 0.034), 2.0, 0), (clack(1250, 0.012), 0.7, 0.006), (hp(noise(0.05), 2600) * env(0.05, 0.007), 0.9, 0.004),
                       (sweep(0.12, 190, 60, 0.03) * env(0.12, 0.035), 1.0, 0),
                       (osc(np.geomspace(260, 1900, n_of(0.36))) * bump(0.36, 0.24, 0.1), 0.34, 0.01),
                       (osc(np.geomspace(390, 2850, n_of(0.36)), "saw") * bump(0.36, 0.25, 0.09), 0.07, 0.01),
                       (crackle(0.2, 0.04, 0.06), 1.4, 0.01)), -3.0)
    single("weapons", "volt_draw", "Volt rifle drawn, its cells humming",
           lambda: mix((slide(0.24, 450, 1700), 1.4, 0), (clack(600, 0.022), 1.1, 0.21), (charge(0.36, 160, 980), 0.26, 0.05),
                       (crackle(0.2, 0.03, 0.06), 0.9, 0.2)), -5.0)
    # An explosion more than a pop: a bright crack and a burst of grit over a deep, saturated push, then a low roll.
    # Weighted between the pistol and the sniper rifle, and gone by the next shot (0.35 s).
    def blast(i):
        d = 0.4
        body = mix((shot(d, 0.014, 0.085, 190, 2600, 4.0, 0.3), 1.0, 0),
                   (sweep(d, 150, 40, 0.04) * env(d, 0.11, 0.001), 0.7, 0),
                   (bp(noise(d), 480, 1.2) * env(d, 0.06, 0.002), 0.9, 0.004),
                   (lp(noise(d), 900) * env(d, 0.13, 0.01), 1.0, 0.02))
        snap = mix((hp(noise(0.05), 1800) * env(0.05, 0.0045, 0.0001), 1.0, 0),
                   (bp(noise(0.05), 3200, 0.9) * env(0.05, 0.009, 0.0002), 1.0, 0))
        grit = hp(noise(d), 2500) * env(d, 0.035, 0.001)
        x = sat(mix((sat(body, 1.6), 1.0, 0), (snap / np.abs(snap).max(), 2.0, 0), (grit, 1.0, 0.003)), 3.0)
        roll = lp(noise(d), 550) * env(d, 0.14, 0.05)
        x = mix((x, 1.0, 0), (roll / np.abs(roll).max(), 0.3, 0.05))[:n_of(0.5)]
        return x * np.exp(-np.maximum(0, np.arange(len(x)) / SR - 0.3) / 0.04)
    variants("weapons", "heavy_pistol_fire", 3, "Heavy pistol shot", blast, -1.0)
    variants("weapons", "heavy_pistol_far", 2, "Distant heavy pistol", lambda i: far_shot(0.5, 0.1), -2.2)
    single("weapons", "heavy_pistol_reload_out", "Heavy pistol magazine released",
           lambda: mix((clack(760, 0.018), 1.2, 0), (slide(0.16, 1500, 450), 1.5, 0.04), (clack(420, 0.02), 0.5, 0.15)), -4.0)
    single("weapons", "heavy_pistol_reload_in", "Heavy pistol magazine seated",
           lambda: mix((slide(0.1, 500, 1300), 1.0, 0), (clack(460, 0.026), 1.6, 0.09), (clack(1050), 0.4, 0.105)), -3.0)
    single("weapons", "heavy_pistol_reload_finish", "Heavy pistol slide let go",
           lambda: mix((clack(1300, 0.012), 0.7, 0), (slide(0.08, 2200, 1000), 0.9, 0.02), (clack(640, 0.026, 0.12), 1.5, 0.09)), -3.0)
    single("weapons", "heavy_pistol_draw", "Heavy pistol drawn",
           lambda: mix((slide(0.18, 380, 1300), 1.3, 0), (clack(620, 0.022), 1.1, 0.15), (charge(0.22, 120, 520), 0.2, 0.04)), -5.0)
    # Shotgun: a wide, low boom instead of a crack, with a short rain of grit behind it. The body is over before the pump is heard (0.3 s).
    def boom(i):
        d = 0.6
        body = mix((shot(d, 0.012, 0.11, 150, 1500, 4.6, 0.35), 1.0, 0),
                   (sweep(d, 118, 33, 0.05) * env(d, 0.15, 0.001), 1.1, 0),
                   (bp(noise(d), 330, 0.9) * env(d, 0.085, 0.002), 1.3, 0.003),
                   (lp(noise(d), 1500) * env(d, 0.12, 0.004), 1.0, 0.012))
        grit = hp(noise(d) * (RNG.uniform(0, 1, n_of(d)) > 0.93), 1600) * env(d, 0.07, 0.004)
        x = sat(mix((sat(body, 2.0), 1.0, 0), (hp(noise(0.05), 1500) * env(0.05, 0.006, 0.0001), 1.1, 0), (grit, 1.4, 0.01)), 2.8)
        return room(x, 0.35, 0.12, 0.6, 1800)
    variants("weapons", "shotgun_fire", 3, "Shotgun shot: a wide, low boom", boom, -0.8)
    variants("weapons", "shotgun_far", 2, "Distant shotgun", lambda i: far_shot(0.65, 0.13), -2.0)
    single("weapons", "shotgun_pump", "Shotgun pump drawn back and pushed home",
           lambda: mix((clack(780, 0.016), 0.9, 0), (slide(0.11, 700, 2000), 1.5, 0.01), (clack(520, 0.024), 1.4, 0.1),
                       (slide(0.1, 2100, 800), 1.4, 0.19), (clack(400, 0.03, 0.1), 1.8, 0.27), (clack(1300, 0.01), 0.5, 0.275)), -3.0)
    single("weapons", "shotgun_open", "Shotgun turned over to load it",
           lambda: mix((slide(0.14, 500, 1300), 1.2, 0), (clack(980, 0.012), 0.8, 0.11)), -8.0)
    single("weapons", "shotgun_shell_in", "Shell pressed into the shotgun",
           lambda: mix((slide(0.06, 900, 1900), 1.0, 0), (clack(470, 0.022), 1.7, 0.045), (clack(1500, 0.009), 0.6, 0.06)), -4.0)
    single("weapons", "shotgun_shell_out", "Spent shell leaves the shotgun",
           lambda: mix((clack(1700, 0.008), 0.8, 0), (bell(1870, 0.12, 0.03), 0.35, 0.05), (bell(1420, 0.12, 0.03), 0.3, 0.12)), -9.0)
    single("weapons", "shotgun_draw", "Shotgun drawn",
           lambda: mix((slide(0.22, 320, 1100), 1.4, 0), (clack(430, 0.028), 1.4, 0.19), (charge(0.26, 100, 420), 0.18, 0.05)), -5.0)
    single("weapons", "pickup", "Weapon or its ammunition picked up from the map",
           lambda: mix((clack(620, 0.02), 1.0, 0), (slide(0.12, 700, 2300), 0.9, 0.03), (clack(1400, 0.014), 0.7, 0.13),
                       (bell(587.33, 0.3, 0.07), 0.5, 0.05), (bell(880, 0.4, 0.1), 0.6, 0.14)), -4.0)
    single("weapons", "pickup_respawn", "A map pickup is back",
           lambda: room(mix((charge(0.45, 180, 760), 0.8, 0), (bell(440, 0.4, 0.12), 0.7, 0.28), (bell(659.25, 0.6, 0.16), 0.9, 0.36)),
                        0.3, 0.12), -4.0)
    single("weapons", "dry_fire", "Empty-magazine click",
           lambda: mix((clack(1900, 0.006), 1, 0), (clack(900, 0.008), 0.5, 0.045)), -5.0)
    single("weapons", "smg_reload_out", "SMG magazine released",
           lambda: mix((clack(850), 1, 0), (slide(0.16, 2200, 700), 1.6, 0.04), (charge(0.2, 900, 260), 0.12, 0.02)), -4.0)
    single("weapons", "smg_reload_in", "SMG cell seated",
           lambda: mix((slide(0.12, 600, 1800), 1.2, 0), (clack(520, 0.022), 1.4, 0.11), (clack(1500), 0.5, 0.125)), -3.0)
    single("weapons", "smg_reload_finish", "SMG bolt and power-up",
           lambda: mix((clack(1100), 0.9, 0), (slide(0.09, 1500, 3200), 1.1, 0.03), (clack(1700, 0.016, 0.2), 1.1, 0.12),
                       (charge(0.22, 300, 1500), 0.22, 0.06)), -3.0)
    single("weapons", "pistol_reload_out", "Pistol magazine released",
           lambda: mix((clack(1300), 1, 0), (slide(0.1, 2800, 1200), 1.2, 0.035)), -5.0)
    single("weapons", "pistol_reload_in", "Pistol cell seated",
           lambda: mix((slide(0.07, 900, 2200), 0.9, 0), (clack(780, 0.018), 1.3, 0.065)), -4.0)
    single("weapons", "pistol_reload_finish", "Pistol slide release",
           lambda: mix((clack(1500, 0.012), 0.8, 0), (clack(2300, 0.014, 0.25), 1.2, 0.06),
                       (charge(0.14, 700, 2000), 0.16, 0.02)), -4.0)
    single("weapons", "smg_draw", "Machine gun drawn",
           lambda: mix((slide(0.2, 500, 1900), 1.3, 0), (clack(700, 0.018), 1.0, 0.17), (charge(0.25, 200, 900), 0.2, 0.05)), -5.0)
    single("weapons", "pistol_draw", "Pistol drawn",
           lambda: mix((slide(0.12, 900, 2600), 1.0, 0), (clack(1600), 0.9, 0.11), (charge(0.16, 500, 1400), 0.15, 0.02)), -6.0)
    single("weapons", "katana_draw", "Katana drawn (blade ring)",
           lambda: mix((slide(0.22, 2500, 7500), 1.4, 0),
                       (sum(tone(0.5, f) * env(0.5, 0.13, 0.05) for f in (2750, 4130, 5980)), 0.16, 0.12)), -6.0)
    single("weapons", "gun_holster", "Gun put away",
           lambda: mix((slide(0.14, 1700, 500), 1.0, 0), (clack(600, 0.016), 0.7, 0.1)), -8.0)
    single("weapons", "katana_holster", "Katana sheathed",
           lambda: mix((slide(0.2, 5000, 1800), 1.0, 0), (clack(1000, 0.014, 0.15), 0.8, 0.18)), -8.0)

    def swing(i):
        d = 0.3
        peak = 0.1 + 0.012 * i
        f = 500 + (3000 + 500 * i) * bump(d, peak, 0.06)
        return mix((bp(noise(d), f, 2.2) * bump(d, peak, 0.048), 2.0, 0),
                   (osc(f * 0.5) * bump(d, peak, 0.04), 0.12, 0),
                   (tone(d, 3400 + 260 * i) * bump(d, peak + 0.02, 0.05), 0.04, 0))
    variants("weapons", "katana_swing", 3, "Katana swing whoosh", swing, -4.0)

    def flesh(i):
        d = 0.35
        return room(sat(mix((bp(noise(d), 1700 + 250 * i, 0.8) * env(d, 0.028), 2.0, 0),
                            (sweep(d, 260, 62, 0.035) * env(d, 0.07), 1.5, 0),
                            (lp(noise(d), 500) * env(d, 0.09, 0.012), 1.4, 0.015),
                            (sweep(d, 3400, 700, 0.03, "square") * env(d, 0.035), 0.22, 0),
                            (tone(d, 2900 + 180 * i) * env(d, 0.08), 0.12, 0)), 2.2), 0.08, 0.06)
    variants("weapons", "katana_hit", 2, "Katana cuts a body", flesh, -1.0)

    def clang(i):
        d = 0.6
        parts = [(tone(d, f * (1 + 0.04 * i)) * env(d, tau), g, 0) for f, tau, g in
                 ((1180, 0.11, 0.6), (2790, 0.14, 0.7), (4310, 0.09, 0.45), (6650, 0.05, 0.3))]
        parts += [(hp(noise(0.08), 2500) * env(0.08, 0.008), 1.6, 0), (sweep(0.2, 300, 110, 0.02) * env(0.2, 0.03), 0.8, 0)]
        return room(mix(*parts), 0.2, 0.07, 0.6, 6000)
    variants("weapons", "katana_wall", 2, "Katana strikes a wall", clang, -3.0)

    # The peak comes with the hit, 0.40 s after the start: `melee_hit_delay` of hammer.tres.
    def heave(i):
        d = 0.52
        f = 140 + (820 + 90 * i) * bump(d, 0.36, 0.1)
        return mix((bp(noise(d), f, 1.4) * bump(d, 0.36, 0.085), 2.4, 0),
                   (bp(noise(d), 260, 1.2) * bump(d, 0.13, 0.08), 0.7, 0),
                   (osc(np.linspace(70, 210, n_of(d))) * bump(d, 0.32, 0.12), 0.5, 0),
                   (osc(np.linspace(420, 1500 + 80 * i, n_of(d)), "saw") * bump(d, 0.36, 0.07), 0.06, 0))
    variants("weapons", "hammer_swing", 2, "Hammer heaved up and brought down", heave, -4.0)

    # Low and long where the guns are sharp: a drop to the bottom, rubble, and an electric ring running outwards.
    def slam(i):
        d = 0.8
        x = mix((sweep(d, 150 + 8 * i, 33, 0.07) * env(d, 0.2, 0.002), 2.2, 0),
                (lp(noise(d), 900) * env(d, 0.06), 2.0, 0),
                (hp(noise(d), 2400) * env(d, 0.012), 0.7, 0),
                (lp(noise(d), 320) * env(d, 0.2, 0.02), 1.4, 0.03),
                (sweep(d, 1700 + 150 * i, 130, 0.12, "saw") * env(d, 0.12, 0.004), 0.32, 0.01),
                (bp(noise(d), np.linspace(2600, 500, n_of(d)), 1.6) * bump(d, 0.16, 0.09), 0.5, 0))
        return room(sat(x, 3.0), 0.5, 0.12, 0.6, 1800)
    variants("weapons", "hammer_slam", 3, "Hammer shockwave", slam, -0.6)
    variants("weapons", "hammer_far", 2, "Distant hammer shockwave",
             lambda i: mix((far_shot(0.8, 0.17), 1.0, 0), (sweep(0.8, 95, 32, 0.12) * env(0.8, 0.24, 0.004), 0.5, 0)), -1.5)
    variants("weapons", "hammer_hit", 2, "Hammer crushes a body",
             lambda i: room(sat(mix((sweep(0.4, 190 + 15 * i, 45, 0.04) * env(0.4, 0.09), 2.0, 0),
                                    (bp(noise(0.4), 850, 0.8) * env(0.4, 0.04), 2.0, 0),
                                    (bp(noise(0.4), 2300 + 200 * i, 2.5) * env(0.4, 0.02), 1.0, 0.03),
                                    (sweep(0.4, 2600, 400, 0.05, "square") * env(0.4, 0.05), 0.25, 0)), 2.6), 0.12, 0.07), -1.0)
    single("weapons", "hammer_empty", "Hammer burns out after its last charge",
           lambda: mix((charge(0.6, 1300, 90), 0.8, 0), (osc(np.linspace(300, 40, n_of(0.6)), "saw") * bump(0.6, 0.2, 0.14), 0.5, 0),
                       *[(hp(noise(0.03), 3000) * env(0.03, 0.005), 0.8 - 0.1 * k, 0.06 + 0.07 * k + 0.02 * (k % 2)) for k in range(6)],
                       (clack(420, 0.03), 1.0, 0.5)), -4.0)
    single("weapons", "hammer_draw", "Hammer shouldered and charged up",
           lambda: mix((slide(0.3, 300, 1100), 1.4, 0), (clack(380, 0.03), 1.4, 0.24), (charge(0.45, 80, 420), 0.4, 0.05)), -5.0)

    def impact(i):
        d = 0.16
        return mix((hp(noise(d), 1500 + 500 * i) * env(d, 0.01), 1.0, 0),
                   (bp(noise(d), 500 + 260 * i, 2.0) * env(d, 0.025), 1.8, 0),
                   (sweep(d, 2600 - 400 * i, 500, 0.012) * env(d, 0.018), 0.35, 0.001),
                   (hp(noise(d), 4000) * env(d, 0.03), 0.2, 0.02))
    variants("weapons", "impact", 3, "Bullet hits a surface", impact, -3.0)

    def whiz(i):
        d = 0.26
        f = np.linspace(5200 - 500 * i, 900, n_of(d))
        return mix((bp(noise(d), f, 5.0) * bump(d, 0.09, 0.035), 3.0, 0),
                   (osc(f * 0.45) * bump(d, 0.095, 0.03), 0.25, 0),
                   (hp(noise(0.02), 3000) * env(0.02, 0.003), 0.8, 0.07))
    variants("weapons", "whiz", 3, "Near miss passing the local player", whiz, -3.0)


# --- characters ----------------------------------------------------------------------------------

def characters():
    def hard(i):
        d = 0.14
        return room(mix((sweep(d, 190 + 14 * i, 70, 0.018) * env(d, 0.026), 1.0, 0),
                        (bp(noise(d), 1500 + 230 * i, 1.4) * env(d, 0.012), 1.5, 0.002),
                        (hp(noise(d), 3800) * env(d, 0.006), 0.35, 0.022),
                        (tone(d, 920 + 70 * i) * env(d, 0.016), 0.1, 0)), 0.05, 0.05)
    variants("character", "step_hard", 4, "Boot on stone, metal or wood", hard, -3.0)

    def soft(i):
        d = 0.19
        grain = hp(noise(d), 2400) * (RNG.uniform(0, 1, n_of(d)) > 0.93)
        return mix((sweep(d, 125 + 10 * i, 55, 0.02) * env(d, 0.03, 0.003), 1.0, 0),
                   (lp(noise(d), 750 + 90 * i) * env(d, 0.035, 0.006), 1.6, 0),
                   (grain * env(d, 0.045, 0.012), 0.9, 0.008))
    variants("character", "step_soft", 4, "Boot on grass or earth", soft, -4.0)
    single("character", "jump", "Jump: suit servo and push-off",
           lambda: mix((bp(noise(0.2), np.linspace(500, 1800, n_of(0.2)), 1.2) * bump(0.2, 0.06, 0.045), 1.6, 0),
                       (charge(0.18, 260, 620), 0.22, 0), (sweep(0.12, 170, 80, 0.02) * env(0.12, 0.022), 0.7, 0)), -6.0)

    def crouch_slide():
        # Loud at the start and fading, like the speed, so that a slide cut short does not stand out.
        d = 0.8
        fade = np.exp(-t_of(d) / 0.3) * np.minimum(1, t_of(d) / 0.02)
        grain = 0.6 + 0.4 * lp(noise(d), 60) / 0.05
        scrape = bp(noise(d), np.linspace(1900, 650, n_of(d)), 0.8) * np.clip(grain, 0.2, 1.4)
        return mix((scrape * fade, 1.6, 0), (lp(noise(d), 420) * fade, 1.3, 0),
                   (hp(noise(d), 3600) * fade ** 2, 0.22, 0), (sweep(0.16, 150, 60, 0.025) * env(0.16, 0.035), 0.9, 0),
                   (charge(0.3, 520, 210), 0.12, 0))
    single("character", "slide", "Crouch slide: drop, then boots and suit scraping along", crouch_slide, -5.0)

    def dodge_roll():
        # A whoosh with the push-off, then the back and the boots coming down in the second half.
        d = 0.46
        air = bp(noise(d), 380 + 1500 * bump(d, 0.12, 0.09), 1.1) * bump(d, 0.12, 0.085)
        cloth = bp(noise(d), 1500, 0.8) * bump(d, 0.2, 0.09) * np.clip(0.6 + 8 * lp(noise(d), 60), 0.2, 1.4)
        return mix((air, 2.2, 0), (cloth, 0.7, 0), (sweep(0.14, 160, 65, 0.025) * env(0.14, 0.03), 0.6, 0),
                   (lp(noise(0.16), 520) * env(0.16, 0.035, 0.008), 1.5, 0.17), (sweep(0.16, 130, 52, 0.03) * env(0.16, 0.04, 0.004), 0.9, 0.17),
                   (lp(noise(0.12), 1100) * env(0.12, 0.022, 0.003), 0.8, 0.33), (charge(0.25, 300, 640), 0.1, 0))
    single("character", "roll", "Dodge roll: whoosh, then back and boots touching down", dodge_roll, -5.0)
    single("character", "land_soft", "Light landing",
           lambda: mix((sweep(0.22, 150, 55, 0.025) * env(0.22, 0.05), 1.0, 0),
                       (lp(noise(0.2), 1300) * env(0.2, 0.03), 1.2, 0), (clack(900, 0.008), 0.15, 0.015)), -4.0)
    single("character", "land_hard", "Heavy landing after a drop",
           lambda: room(sat(mix((sweep(0.4, 180, 40, 0.05) * env(0.4, 0.11), 1.6, 0),
                                (lp(noise(0.35), 900) * env(0.35, 0.07), 1.5, 0),
                                (clack(650, 0.02), 0.45, 0.025), (clack(1200, 0.012), 0.25, 0.07)), 2.0), 0.1, 0.07), -1.5)
    def splash():
        d = 1.15
        slap = lp(noise(0.12), 2200) * env(0.12, 0.025)
        plunge = sweep(0.45, 170, 46, 0.09) * env(0.45, 0.13, 0.004)
        spray = bp(noise(d), 900 + 2600 * np.exp(-t_of(d) / 0.2), 0.8) * env(d, 0.23, 0.012)
        x = [(slap, 1.3, 0), (plunge, 1.3, 0.01), (spray, 1.6, 0.015)]
        for k in range(9):  # drops falling back, and air coming up
            f = RNG.uniform(480, 1300)
            x.append((osc(f * (1 + 5.0 * t_of(0.05))) * env(0.05, 0.014, 0.003), RNG.uniform(0.08, 0.2), RNG.uniform(0.3, 0.95)))
        return sat(mix(*x), 1.5)
    single("character", "splash", "Somebody falls into the sea", splash, -2.0)

    single("character", "hurt", "Local player takes damage (thud and suit crackle)",
           lambda: sat(mix((sweep(0.28, 210, 52, 0.03) * env(0.28, 0.07), 1.5, 0),
                           (lp(noise(0.25), 800) * env(0.25, 0.04), 1.4, 0),
                           (bp(noise(0.16), 2600, 2.0) * (tone(0.16, 71, "square") > 0) * env(0.16, 0.05), 0.9, 0.01)), 1.8), -2.0)
    single("character", "suit_zap", "Another character's suit is hit",
           lambda: mix((sweep(0.18, 1900, 500, 0.04, "square") * (tone(0.18, 96, "square") * 0.5 + 0.5) * env(0.18, 0.05), 0.5, 0),
                       (hp(noise(0.14), 2500) * env(0.14, 0.03), 0.6, 0), (sweep(0.1, 260, 110, 0.02) * env(0.1, 0.025), 0.7, 0)), -4.0)

    def death():
        d = 0.9
        gate = (tone(d, 23, "square") * 0.35 + 0.65)
        return room(sat(mix((sweep(d, 780, 55, 0.22, "saw") * gate * env(d, 0.3), 0.8, 0),
                            (lp(noise(d), np.linspace(3500, 200, n_of(d))) * env(d, 0.16), 1.2, 0),
                            (sweep(0.3, 160, 42, 0.05) * env(0.3, 0.09), 1.1, 0.28),
                            (hp(noise(d), 3000) * (RNG.uniform(0, 1, n_of(d)) > 0.985) * env(d, 0.3), 1.2, 0.05)), 1.5), 0.3, 0.09)
    single("character", "death", "Suit shutdown on death", death, -2.0)

    def respawn():
        d = 0.9
        parts = [(tone(d, f) * (0.6 + 0.4 * tone(d, 13 + i)) * env(d, 0.22, 0.06), 0.35, i * 0.06)
                 for i, f in enumerate((523.25, 783.99, 1046.5, 1567.98, 2093.0))]
        parts.append((bp(noise(d), np.linspace(600, 6000, n_of(d)), 4.0) * bump(d, 0.3, 0.15), 1.2, 0))
        return room(mix(*parts), 0.35, 0.1, 0.65, 6000)
    single("character", "respawn", "Respawn shimmer", respawn, -4.0)


# --- feedback, interface, stingers ---------------------------------------------------------------

def bell(f, dur=0.3, tau=0.08, bright=0.35):
    return (tone(dur, f) + bright * tone(dur, f * 2.0) * env(dur, tau * 0.6)
            + bright * 0.5 * tone(dur, f * 3.01) * env(dur, tau * 0.3)) * env(dur, tau, 0.002)


def feedback_and_ui():
    single("feedback", "hit_marker", "Your shot hit",
           lambda: mix((sweep(0.07, 2500, 1750, 0.01) * env(0.07, 0.013), 1, 0), (hp(noise(0.03), 3500) * env(0.03, 0.004), 0.7, 0)), -4.0)
    single("feedback", "hit_headshot", "Your shot hit a head",
           lambda: mix((bell(2637, 0.32, 0.075), 1, 0), (bell(3951, 0.28, 0.05), 0.55, 0.012), (hp(noise(0.03), 3000) * env(0.03, 0.004), 0.8, 0)), -3.0)
    single("feedback", "kill", "Kill confirmed",
           lambda: mix((bell(783.99, 0.3, 0.06), 0.8, 0), (bell(1174.66, 0.4, 0.11), 1.0, 0.065), (sweep(0.15, 220, 90, 0.03) * env(0.15, 0.04), 0.7, 0)), -4.0)

    def heartbeat():
        thump = lp(sweep(0.2, 95, 48, 0.03) * env(0.2, 0.05, 0.006), 220)
        return mix((thump, 1.0, 0), (thump, 0.65, 0.2))
    single("feedback", "heartbeat", "Low health pulse (below 25 hp)", heartbeat, -4.0)
    single("feedback", "selector_move", "Weapon selector highlight moved",
           lambda: mix((sweep(0.06, 1400, 1150, 0.02) * env(0.06, 0.013), 1, 0), (clack(3000, 0.004), 0.12, 0)), -8.0)
    single("feedback", "selector_confirm", "Weapon selector confirm",
           lambda: mix((bell(880, 0.12, 0.03), 1, 0), (bell(1318.5, 0.18, 0.05), 1, 0.038)), -6.0)

    single("ui", "ui_hover", "Menu hover", lambda: tone(0.05, 1760) * env(0.05, 0.011, 0.003), -11.0)
    single("ui", "ui_click", "Menu click",
           lambda: mix((sweep(0.09, 700, 1150, 0.02) * env(0.09, 0.025), 1, 0), (hp(noise(0.02), 3000) * env(0.02, 0.003), 0.4, 0)), -6.0)
    single("ui", "ui_back", "Menu back", lambda: sweep(0.14, 900, 420, 0.04) * env(0.14, 0.04, 0.002), -7.0)
    single("ui", "ui_start", "Start match button",
           lambda: room(mix((sweep(0.35, 80, 45, 0.05) * env(0.35, 0.1), 1.2, 0), (charge(0.35, 300, 1400), 0.35, 0),
                            (bell(587.33, 0.35, 0.12), 0.5, 0.1), (bell(880, 0.4, 0.15), 0.6, 0.18)), 0.3, 0.1), -3.0)


def note(semi):  # semitones from A3
    return 220.0 * 2 ** (semi / 12)


def brass(semi, dur, bright=2400):
    t = t_of(dur)
    s = sum(tone(dur, note(semi) * d, "saw") for d in (0.996, 1.0, 1.005))
    e = np.minimum(1, t / 0.015) * np.minimum(1, (dur - t) / (dur * 0.35)) * (0.7 + 0.3 * np.exp(-t / 0.15))
    return lp(s, 600 + bright * np.exp(-t / (dur * 0.7))) * e / 3


def drum(dur=0.6):
    return sweep(dur, 130, 42, 0.05) * env(dur, 0.14) + lp(noise(dur), 900) * env(dur, 0.04) * 0.7


def phrase(notes, drums, tail=0.6):
    """notes: (start, duration, semitones, gain); drums: (start, gain)."""
    parts = [(brass(s, d), g, o) for o, d, s, g in notes] + [(drum(), g, o) for o, g in drums]
    return room(mix(*parts), tail, 0.14, 0.7, 4000)


def stereo_wide(x):
    a, b = n_of(0.011), n_of(0.022)
    return np.stack([x + 0.25 * np.concatenate([np.zeros(a), x[:-a]]),
                     x + 0.25 * np.concatenate([np.zeros(b), x[:-b]])], axis=1)


def stinger(name, purpose, make, peak=-2.0):
    seed(name)
    x = hp(make(), 30.0)
    fade = n_of(0.12) if len(x) > n_of(1) else n_of(0.01)
    x[-fade:] *= np.linspace(1, 0, fade)
    w = stereo_wide(x)
    w *= 10 ** (peak / 20) / np.max(np.abs(w))
    write(OUT / f"{name}.wav", w, False)
    INDEX.append(("stingers", name, purpose, w, peak, False))


def stingers():
    stinger("match_start", "Match begins", lambda: phrase(
        [(0.0, 0.35, -12, 1), (0.18, 0.35, -5, 1), (0.36, 0.35, 0, 1), (0.56, 1.5, 7, 0.9),
         (0.56, 1.5, 0, 0.9), (0.56, 1.5, 3, 0.7), (0.56, 1.5, -12, 1)], [(0.0, 0.8), (0.56, 1.2)]))
    stinger("countdown_tick", "Countdown number", lambda: mix(
        (bell(660, 0.22, 0.06, 0.5), 1, 0), (sweep(0.1, 200, 90, 0.02) * env(0.1, 0.03), 0.6, 0)), -5.0)
    stinger("countdown_go", "Countdown go", lambda: room(mix(
        (bell(1320, 0.55, 0.18, 0.5), 1, 0), (bell(1980, 0.5, 0.14), 0.45, 0),
        (bell(660, 0.55, 0.16), 0.6, 0), (drum(0.5), 0.8, 0)), 0.3, 0.12), -3.0)
    stinger("one_minute", "One minute remaining", lambda: phrase(
        [(0.0, 0.3, 7, 1), (0.34, 0.3, 7, 1), (0.68, 0.9, 10, 1), (0.68, 0.9, -2, 0.7)],
        [(0.0, 0.5), (0.34, 0.5), (0.68, 0.8)], 0.5), -3.0)
    stinger("victory", "Your team won", lambda: phrase(
        [(0.0, 0.3, 3, 1), (0.22, 0.3, 7, 1), (0.44, 0.3, 10, 1), (0.66, 0.6, 15, 1),
         (1.2, 1.9, 15, 0.8), (1.2, 1.9, 10, 0.8), (1.2, 1.9, 7, 0.8), (1.2, 1.9, -9, 1), (1.2, 1.9, 3, 0.8)],
        [(0.0, 0.8), (0.66, 0.8), (1.2, 1.4)], 0.8))
    stinger("defeat", "Your team lost", lambda: phrase(
        [(0.0, 0.6, 3, 1), (0.45, 0.6, 2, 1), (0.9, 0.7, -2, 1), (1.45, 1.8, -5, 0.9),
         (1.45, 1.8, -9, 0.9), (1.45, 1.8, -17, 1), (0.0, 1.4, -9, 0.6)], [(0.0, 1.0), (1.45, 1.3)], 0.6))
    stinger("draw", "Match drawn", lambda: phrase(
        [(0.0, 0.45, 0, 1), (0.4, 0.45, 5, 1), (0.8, 1.6, 0, 0.9), (0.8, 1.6, 5, 0.8), (0.8, 1.6, 7, 0.7),
         (0.8, 1.6, -12, 1)], [(0.0, 0.7), (0.8, 1.0)], 0.7))


# --- loops ---------------------------------------------------------------------------------------

def shaped_noise(n, shape):
    """Exactly periodic noise with spectrum `shape(freqs)`, so it loops without a seam."""
    spec = np.fft.rfft(RNG.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    x = np.fft.irfft(spec * shape(np.maximum(f, 1.0)), n)
    return x / np.std(x)


def lfo(n, cycles, phase):
    return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * np.arange(n) / n + phase)


def band(lo, hi):
    return lambda f: 1 / (1 + (lo / f) ** 4) / (1 + (f / hi) ** 4) / np.sqrt(f)


def ambience():
    seed("ambience_sea_wind")
    n = n_of(30.0)
    channels = []
    for c in range(2):
        ph = c * 0.9
        rumble = shaped_noise(n, band(45, 380)) * (0.55 + 0.45 * lfo(n, 4, ph))
        surf = shaped_noise(n, band(350, 2600)) * (0.08 + lfo(n, 5, 1.7 + ph * 0.4) ** 4 + 0.6 * lfo(n, 3, 4.0 + ph) ** 5)
        foam = shaped_noise(n, band(2500, 8000)) * lfo(n, 5, 1.1 + ph * 0.4) ** 7
        wind = shaped_noise(n, band(280, 750)) * (0.25 + lfo(n, 2, 2.0 + ph * 2) ** 2)
        whistle = shaped_noise(n, lambda f: np.exp(-((f - 820) / 60.0) ** 2)) * lfo(n, 3, 0.5 + ph) ** 6
        channels.append(rumble * 0.55 + surf * 0.4 + foam * 0.16 + wind * 0.45 + whistle * 0.07)
    x = np.stack(channels, axis=1)
    x = np.tanh(x / np.max(np.abs(x)) * 1.6)
    save("ambience", "ambience_sea_wind", x, "Sea and wind bed, seamless 30 s loop", -3.0, True)

    seed("lamp_hum")
    n = n_of(4.0)
    t = np.arange(n) / SR
    x = sum(g * np.sin(2 * np.pi * f * t + p) for f, g, p in
            ((60, 0.5, 0), (120, 1.0, 1.0), (180, 0.35, 2.0), (240, 0.5, 0.3), (360, 0.2, 1.4), (480.5, 0.1, 0)))
    x = x * (0.85 + 0.15 * np.sin(2 * np.pi * 2 * t))
    x += shaped_noise(n, lambda f: np.exp(-((f - 2400) / 500.0) ** 2)) * 0.07 * (0.6 + 0.4 * np.sin(2 * np.pi * 120 * t))
    save("ambience", "lamp_hum", x, "Lighthouse lamp electrical hum, loop", -6.0, True)

    # The rooftop map: traffic far below, wind over the edges, now and then a horn or a siren streets away.
    seed("ambience_city")
    n = n_of(30.0)
    t = np.arange(n) / SR
    channels = []
    for c in range(2):
        ph = c * 0.8
        traffic = shaped_noise(n, band(40, 420)) * (0.75 + 0.25 * lfo(n, 5, ph))
        tyres = shaped_noise(n, band(500, 1500)) * (0.15 + lfo(n, 7, 0.6 + ph) ** 3 + 0.6 * lfo(n, 4, 3.0 - ph) ** 5)
        wind = shaped_noise(n, band(240, 700)) * (0.2 + lfo(n, 3, 2.2 + ph) ** 3)
        x = traffic * 0.7 + tyres * 0.16 + wind * 0.4
        for at, f, dur, gain in ((6.2, 392.0, 0.5, 0.16), (6.9, 392.0, 0.22, 0.12), (21.4, 311.0, 0.7, 0.13)):
            u = np.clip((t - at - c * 0.012) / dur, 0, 1)
            x += gain * np.sin(np.pi * u) ** 0.5 * (np.sin(2 * np.pi * f * t) + 0.6 * np.sin(2 * np.pi * f * 1.26 * t))
        u = np.clip((t - 11.0) / 8.0, 0, 1)
        pitch = 610 + 130 * np.sin(2 * np.pi * 0.375 * (t - 11.0))
        x += 0.10 * np.sin(np.pi * u) ** 2 * np.sin(2 * np.pi * np.cumsum(pitch) / SR)
        channels.append(x)
    x = np.stack(channels, axis=1)
    x = np.tanh(x / np.max(np.abs(x)) * 1.5)
    save("ambience", "ambience_city", x, "Night city far below: traffic, wind, a horn, a siren; seamless 30 s loop", -3.0, True)


# --- index ---------------------------------------------------------------------------------------

def analyse(x):
    mono = x if x.ndim == 1 else x.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono)) ** 2
    centroid = (np.fft.rfftfreq(len(mono), 1 / SR) * spec).sum() / spec.sum()
    a = np.abs(mono)
    block = n_of(0.005)
    blocks = np.array([a[i:i + block].max() for i in range(0, len(a), block)])
    top = int(np.argmax(blocks))
    below = np.nonzero(blocks[top:] < blocks[top] * 0.1)[0]
    decay = (below[0] if len(below) else len(blocks) - top) * 5
    rms = 20 * np.log10(np.sqrt((mono ** 2).mean()) + 1e-9)
    return len(mono) / SR, rms, centroid, top * 5, decay


def write_index():
    lines = ["# Audio index", "",
             "Generated by `tools/gen_audio.py` (do not edit). All WAVs are original synthesis, 44.1 kHz 16-bit.",
             "Attack = time to the loudest 5 ms block; decay = time from there to the first block 20 dB down.", "",
             "| file | category | purpose | length s | peak dBFS | RMS dBFS | centroid Hz | attack ms | decay ms | source |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    for cat, name, purpose, x, peak, loop in INDEX:
        dur, rms, cen, att, dec = analyse(x)
        shape = "loop | loop" if loop else f"{att} | {dec}"
        lines.append(f"| {name}.wav | {cat} | {purpose} | {dur:.2f} | {peak:.1f} | {rms:.1f} | {cen:.0f} | {shape} | synth |")
    for name, purpose, dur, src in (("music/menu.ogg", "Menu music", 96.0, "demo/menu/menu_intro_music.ogg"),
                                    ("music/match.ogg", "Match music", 84.2, "demo/level/level_music.ogg")):
        lines.append(f"| {name} | music | {purpose} | {dur:.1f} | | | | | | demo `{src}`, CC-BY 3.0 |")
    (OUT / "INDEX.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    (OUT / "streams").mkdir(parents=True, exist_ok=True)
    (OUT / "music").mkdir(exist_ok=True)
    weapons()
    characters()
    feedback_and_ui()
    stingers()
    ambience()
    write_index()
    print(f"{len(INDEX)} wav files written to {OUT}")
