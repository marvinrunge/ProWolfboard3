"""Erzeugt alle Klaenge des Spiels synthetisch (eigene Komposition): python3 tools/make_audio.py"""
import numpy as np, wave, os
SR = 22050
rng = np.random.default_rng(4)
OUT = os.path.join(os.path.dirname(__file__), "../audio")

def save(name, x, peak=0.85):
    x = x / max(1e-6, np.abs(x).max()) * peak
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())

def t(d): return np.arange(int(d * SR)) / SR
def noise(d): return rng.uniform(-1, 1, int(d * SR))
def band(x, lo, hi):
    f = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f * ((q > lo) & (q < hi)), len(x))
def note(n): return 440 * 2 ** ((n - 69) / 12)

# --- Effekte
save("jump", band(noise(.25), 500, 5000) * np.exp(-t(.25) * 18) + .5 * np.sin(2 * np.pi * (180 * t(.25) + 500 * t(.25) ** 2)) * np.exp(-t(.25) * 14), .6)
save("land", band(noise(.45), 60, 1800) * np.exp(-t(.45) * 13) + np.sin(2 * np.pi * 70 * t(.45)) * np.exp(-t(.45) * 16), .8)
save("grab", band(noise(.12), 1500, 7000) * np.exp(-t(.12) * 35), .4)
save("rail", sum(np.sin(2 * np.pi * f * t(.5)) * np.exp(-t(.5) * d) for f, d in [(1270, 11), (2130, 15), (3410, 20)]) + band(noise(.5), 2000, 8000) * np.exp(-t(.5) * 9), .5)
c = band(noise(1.0), 80, 3000) * np.exp(-t(1.0) * 5)
for o in (.18, .37, .55):
    s = int(o * SR); h = band(noise(.4), 60, 1500) * np.exp(-t(.4) * 14); c[s:s + len(h)] += h * .7
save("crash", c, .8)
b = np.zeros(int(.6 * SR))
for i, n in enumerate((76, 81, 88)):
    s = int(i * .07 * SR); q = t(.45); b[s:s + len(q)] += (np.sin(2 * np.pi * note(n) * q) + .3 * np.sin(4 * np.pi * note(n) * q)) * np.exp(-q * 9)
save("bone", b, .5)
q = t(1.9); f = 260 + 270 * np.clip(q / .45, 0, 1) ** .7 - 150 * np.clip((q - 1.15) / .75, 0, 1) ** 1.5 + 6 * np.sin(2 * np.pi * 5.5 * q)
ph = 2 * np.pi * np.cumsum(f) / SR
save("howl", (np.sin(ph) + .35 * np.sin(2 * ph) + .12 * np.sin(3 * ph)) * np.clip(q / .12, 0, 1) * np.clip((1.9 - q) / .5, 0, 1), .6)

# --- Schleifen (nahtlos: periodisches Rauschen aus dem Spektrum)
def loop(d, shape):
    m = int(d * SR); q = np.fft.rfftfreq(m, 1 / SR)
    return np.fft.irfft(shape(q) * np.exp(2j * np.pi * rng.uniform(size=len(q))), m)
save("wind", loop(3, lambda q: np.exp(-((q - 500) / 420) ** 2) / (1 + q / 900)), .6)
save("carve", loop(2, lambda q: (q > 700) * np.exp(-((q - 2400) / 1700) ** 2)), .6)
save("grind", loop(2, lambda q: (q > 300) * (1 / (1 + ((q - 1900) / 260) ** 2) + .5 / (1 + ((q - 3300) / 200) ** 2) + .05)), .5)

# --- Musik: 16 Takte Punkrock-Schleife in e-Moll, 158 BPM
bpm = 158; beat = 60 / bpm; bars = 16
N = int(bars * 4 * beat * SR); mix = np.zeros(N)
def put(x, at, g=1.0):
    i = (int(at * beat * SR) + np.arange(len(x))) % N
    np.add.at(mix, i, x * g)
def saw(f, d, det=0.0):
    q = t(d); return sum(2 * ((f * (1 + s) * q + p) % 1) - 1 for s, p in ((-det, .1), (det, .6)))
q = t(.16); kick = np.sin(2 * np.pi * (48 * q + 9 * (1 - np.exp(-q * 32)))) * np.exp(-q * 17)
q = t(.2); snare = band(noise(.2), 900, 8000) * np.exp(-q * 19) + .7 * np.sin(2 * np.pi * 195 * q) * np.exp(-q * 25)
hat = band(noise(.05), 6000, 11000) * np.exp(-t(.05) * 70)
crash = band(noise(1.2), 3000, 11000) * np.exp(-t(1.2) * 3.2)
def chord(root, d, mute=False):
    x = np.tanh(3.2 * (saw(note(root), d, .003) + saw(note(root + 7), d, .004) + .7 * saw(note(root + 12), d, .002)))
    x = band(x, 90, 3300) * np.exp(-t(d) * (13 if mute else 1.6))
    return x * np.clip(t(d) / .004, 0, 1) * np.clip((d - t(d)) / .012, 0, 1)
A = [40, 48, 43, 50]; B = [45, 48, 40, 47]
lead = {8: [(0, 76, 1.5), (1.5, 74, .5), (2, 71, 2)], 9: [(0, 72, 1), (1, 74, 1), (2, 76, 2)], 10: [(0, 79, 1.5), (1.5, 76, .5), (2, 74, 1), (3, 71, 1)], 11: [(0, 74, 3), (3, 71, 1)],
        12: [(0, 76, 1.5), (1.5, 79, .5), (2, 81, 2)], 13: [(0, 79, 1), (1, 76, 1), (2, 72, 2)], 14: [(0, 71, .5), (.5, 74, .5), (1, 76, 1), (2, 79, 1), (3, 83, 1)], 15: [(0, 78, 2), (2, 75, 2)]}
for bar in range(bars):
    root = (A if bar % 8 < 4 else B)[bar % 4] if bar < 8 else (B if bar % 8 < 4 else A)[bar % 4]; o = bar * 4
    if bar % 4 == 0: put(crash, o, .35)
    for e in range(8):
        put(hat, o + e * .5, .3 if e % 2 else .45)
        bq = t(beat * .48); put(np.tanh(2 * saw(note(root - 12), beat * .48, .001)) * np.exp(-bq * 4), o + e * .5, .33)
        if bar < 4 and e % 4: put(chord(root, beat * .46, True), o + e * .5, .32)
    for k in ((0, 1.5, 2, 2.5) if bar % 2 else (0, 2, 2.5)): put(kick, o + k, 1.0)
    for s in (1, 3): put(snare, o + s, .72)
    if bar % 8 == 7:
        for f in range(4): put(snare, o + 3 + f * .25, .45)
    if bar >= 4:
        for s, d in ((0, 1.5), (1.5, 1), (2.5, 1.5)): put(chord(root, beat * d), o + s, .3)
    else: put(chord(root, beat * .9), o, .32)
    for s, n, d in lead.get(bar, []):
        q = t(beat * d); v = np.tanh(1.5 * (saw(note(n) , beat * d, .004))) * np.exp(-q * 1.5) * np.clip((beat * d - q) / .02, 0, 1)
        put(band(v, 300, 4500), o + s, .2)
save("music", np.tanh(mix * .9), .7)
