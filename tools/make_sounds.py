"""Makes the placeholder sound effects (needs numpy): python3 tools/make_sounds.py
Writes mono 16-bit 22050 Hz WAVs to sounds/. Replace any file with your own recording
(same name; a mod can put its own in <mod>/sounds/). The game varies the pitch of each
shot, so one sample per gun is enough. ambient_* files loop."""
import wave
import numpy as np

SR = 22050
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def noise(sec):
    return rng.normal(0, 1, int(SR * sec))


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = a * acc + (1 - a) * x[i]
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def env(sec, attack=0.002, decay=8.0):
    tt = t(sec)
    return np.minimum(1.0, tt / max(attack, 1e-4)) * np.exp(-decay * tt)


def norm(x, peak=0.8):
    m = np.max(np.abs(x))
    return x / m * peak if m > 0 else x


def save(name, x):
    x = np.clip(x, -1, 1)
    with wave.open("sounds/%s.wav" % name, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype(np.int16).tobytes())


def loop_fade(x, fade):
    """Make the end flow into the start so the loop has no click."""
    n = int(SR * fade)
    out = x.copy()
    w = np.linspace(0, 1, n)
    out[:n] = x[:n] * w + x[-n:] * (1 - w)
    return out[:-n]


def thump(sec, f0, f1, decay):
    tt = t(sec)
    f = f1 + (f0 - f1) * np.exp(-tt * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-decay * tt)


def gun(name, sec, body_hz, crack, boom_hz, boom_gain, tail, decay):
    n = noise(sec)
    x = lowpass(n, body_hz) * env(sec, 0.001, decay)
    x += highpass(n, 2500) * crack * env(sec, 0.0005, decay * 2.2)
    x += thump(sec, boom_hz * 2.2, boom_hz, decay * 0.7) * boom_gain
    if tail:
        x += lowpass(noise(sec), 700) * tail * env(sec, 0.02, 3.0)
    save(name, norm(x))


def voice(sec, f0, f1, rough, formants, vib=0.0):
    tt = t(sec)
    f = np.linspace(f0, f1, len(tt)) * (1 + vib * np.sin(2 * np.pi * 5.5 * tt))
    ph = np.cumsum(f) / SR
    src = 2 * (ph % 1.0) - 1
    src += rough * noise(sec)
    out = np.zeros_like(src)
    for fc, g in formants:
        out += lowpass(highpass(src, fc * 0.7), fc * 1.3) * g
    return out


def main():
    # guns: pistol lightest, rapid light, scatter slightly heavy, sniper heavy
    gun("gun_pistol", 0.16, 3500, 0.7, 150, 0.5, 0.0, 22)
    gun("gun_rapid", 0.09, 5000, 0.9, 190, 0.25, 0.0, 34)
    gun("gun_scatter", 0.32, 2400, 0.8, 90, 1.0, 0.25, 12)
    gun("gun_sniper", 0.8, 1800, 1.0, 60, 1.6, 0.5, 6)

    # zombies
    for i, (a, b) in enumerate(((95, 55), (80, 120))):
        x = voice(1.1, a, b, 0.5, [(300, 1.0), (900, 0.5), (1800, 0.15)], 0.06)
        x *= np.sin(np.linspace(0, np.pi, len(x))) ** 0.8
        save("zombie_groan_%d" % i, norm(x, 0.7))
    x = voice(0.45, 140, 90, 0.9, [(500, 1.0), (1400, 0.5)], 0.1) * env(0.45, 0.02, 4.5)
    save("zombie_attack", norm(x, 0.8))
    x = lowpass(noise(0.3), 500) * np.abs(np.sin(2 * np.pi * 6 * t(0.3))) * env(0.3, 0.02, 7)
    x += thump(0.3, 90, 50, 14) * 0.5
    save("zombie_walk", norm(x, 0.6))
    n = 2.4
    x = np.zeros(int(SR * n))
    for k in range(9):          # many shuffles and a low moan, loops
        s = int(rng.uniform(0, n - 0.4) * SR)
        step = lowpass(noise(0.3), 450) * env(0.3, 0.01, 9) + thump(0.3, 80, 45, 12) * 0.4
        x[s:s + len(step)] += step[:len(x) - s]
    x += voice(n, 70, 66, 0.4, [(200, 1.0)], 0.03) * 0.25
    save("zombie_horde", norm(loop_fade(x, 0.25), 0.7))
    x = lowpass(noise(0.22), 1200) * env(0.22, 0.003, 14) + thump(0.22, 200, 80, 18) * 0.7
    save("zombie_hurt", norm(x, 0.7))
    x = highpass(noise(0.3), 1500) * env(0.3, 0.0005, 30) + thump(0.3, 700, 220, 16) * 0.6
    x += np.sin(2 * np.pi * 1700 * t(0.3)) * env(0.3, 0.0005, 40) * 0.4
    save("zombie_headshot", norm(x, 0.85))

    # blocks being chewed and broken
    x = lowpass(noise(0.16), 1800) * env(0.16, 0.001, 30) + thump(0.16, 420, 160, 26) * 0.9      # wood: a dull crack
    x += highpass(noise(0.16), 2500) * env(0.16, 0.0008, 70) * 0.3
    save("block_hit_wood", norm(x, 0.7))
    x = lowpass(noise(0.2), 1400) * env(0.2, 0.001, 24) * 0.9 + thump(0.2, 200, 70, 22) * 1.0     # stone: heavy thud
    save("block_hit_stone", norm(x, 0.75))
    tt = t(0.45)
    x = (np.sin(2 * np.pi * 820 * tt) + 0.6 * np.sin(2 * np.pi * 1330 * tt) + 0.4 * np.sin(2 * np.pi * 2210 * tt)) * env(0.45, 0.0005, 9) * 0.5
    x += highpass(noise(0.45), 3000) * env(0.45, 0.0005, 60) * 0.5                                  # metal: clang
    save("block_hit_metal", norm(x, 0.7))
    x = lowpass(noise(0.5), 2600) * env(0.5, 0.001, 9) + thump(0.5, 300, 80, 9) * 0.8
    for k in range(5):                                                                              # splinters
        sp = int(rng.uniform(0.02, 0.3) * SR)
        c = highpass(noise(0.05), 2000) * env(0.05, 0.0005, 60) * 0.5
        x[sp:sp + len(c)] += c
    save("block_break_wood", norm(x, 0.85))
    x = lowpass(noise(0.7), 1600) * env(0.7, 0.002, 7) + thump(0.7, 150, 45, 6) * 1.3
    for k in range(7):                                                                              # falling rubble
        sp = int(rng.uniform(0.08, 0.55) * SR)
        c = lowpass(noise(0.08), 3000) * env(0.08, 0.001, 35) * 0.5
        x[sp:sp + len(c)] += c
    save("block_break_stone", norm(x, 0.9))
    tt = t(0.8)
    x = (np.sin(2 * np.pi * 540 * tt) + 0.7 * np.sin(2 * np.pi * 915 * tt) + 0.5 * np.sin(2 * np.pi * 1730 * tt)) * env(0.8, 0.0005, 5) * 0.45
    x += lowpass(noise(0.8), 1500) * env(0.8, 0.001, 12) * 0.6 + thump(0.8, 160, 50, 8) * 0.7
    save("block_break_metal", norm(x, 0.85))

    # player
    x = voice(0.35, 220, 140, 0.4, [(500, 1.0), (1500, 0.4)], 0.02) * env(0.35, 0.01, 6)
    x += thump(0.35, 150, 60, 14) * 0.6
    save("player_hurt", norm(x, 0.8))
    x = lowpass(noise(0.14), 900) * env(0.14, 0.004, 22) + thump(0.14, 110, 60, 28) * 0.35
    save("player_step", norm(x, 0.45))

    # ambient loops: 16 s. Noise is cross-faded (equal power) and every tone/modulation has a
    # whole number of cycles in the loop, so the loop point cannot be heard.
    n = 16.0
    L = int(SR * n)
    tt = np.arange(L) / SR

    def per(f):                       # snap a frequency to a whole number of cycles per loop
        return max(1, round(f * n)) / n

    def bed(cut, hp=None, extra=1.5):
        raw = noise(n + extra)
        raw = lowpass(raw, cut)
        if hp:
            raw = highpass(raw, hp)
        k = int(SR * extra)
        w = np.linspace(0, 1, k)
        out = raw[:L].copy()
        out[:k] = raw[:k] * np.sqrt(w) + raw[L:L + k] * np.sqrt(1 - w)
        return out

    def slow(f, depth):               # smooth periodic swell 1-depth..1
        return 1 - depth + depth * (0.5 + 0.5 * np.sin(2 * np.pi * per(f) * tt))

    def put(buf, pos, snd):           # add an event, wrapping around the loop end
        for i in range(len(snd)):
            buf[(pos + i) % L] += snd[i]

    wind = bed(420) * slow(0.19, 0.5) * 1.6 + bed(90) * 0.9
    save("ambient_scatter", norm(wind, 0.35))

    hum = np.sin(2 * np.pi * per(55) * tt) * 0.18 + np.sin(2 * np.pi * per(110.5) * tt) * 0.06
    hum += bed(260) * slow(0.125, 0.5) * 1.0 + bed(1200, 400) * slow(0.31, 0.7) * 0.25      # air through broken walls
    for k in range(4):                                  # soft metal creaks, smooth start and end
        creak = voice(1.0, 380, 300, 0.04, [(700, 1.0)], 0.15) * np.sin(np.linspace(0, np.pi, SR)) ** 2 * 0.12
        put(hum, int((k + rng.uniform(0.1, 0.9)) / 4 * L), creak)
    save("ambient_city", norm(hum, 0.35))

    rustle = bed(3000, 700) * slow(0.25, 0.6) * 0.9 + bed(250) * 0.5
    chirps = np.zeros(L)
    for k in range(14):                                 # distant insects: little smooth chirps
        f = rng.uniform(3600, 4600)
        dur = rng.uniform(0.25, 0.6)
        tc = np.arange(int(SR * dur)) / SR
        ch = np.sin(2 * np.pi * f * tc) * (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(25, 40) * tc)) * np.sin(np.pi * tc / dur) ** 2 * 0.05
        put(chirps, int(rng.uniform(0, L)), ch)
    save("ambient_forest", norm(rustle + chirps, 0.35))

    drone = np.sin(2 * np.pi * per(42) * tt) * 0.3 + np.sin(2 * np.pi * per(63.3) * tt) * 0.2 + bed(150) * 0.9
    for k in range(8):
        f = rng.uniform(900, 1500)
        td = t(0.3)
        drip = np.sin(2 * np.pi * f * td * (1 + 0.3 * np.exp(-td * 30))) * env(0.3, 0.002, 18) * 0.3
        put(drone, int(rng.uniform(0, L)), drip)
    save("ambient_caves", norm(drone, 0.4))
    print("ok")


if __name__ == "__main__":
    main()
