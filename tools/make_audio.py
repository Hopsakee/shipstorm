#!/usr/bin/env python3
"""Makes every sound file of the game from nothing but arithmetic.

No recordings and no samples are used: wind, rain and waves are shaped
noise, thunder is a rumble of low noise, the instruments of the soundtrack
are simple models of a plucked string, a frame drum, a reed flute and bowed
strings, and the sailors' voices are wordless cartoon shouts built from the
overtones of a human voice (those shouts are no longer used: the sailors
now speak, see tools/make_voices.py). Run it from the repository folder:

    python3 tools/make_audio.py

It needs numpy and ffmpeg and writes into the folder audio/. The same
input always gives the same files.
"""
import os
import subprocess
import wave
import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")
rng = np.random.default_rng(30)


def seconds(n):
    return np.arange(int(n * RATE)) / RATE


def shaped_noise(n, low, high, random=rng):
    """Noise that only contains pitches between low and high (in Hz)."""
    count = int(n * RATE)
    spectrum = np.fft.rfft(random.standard_normal(count))
    freqs = np.fft.rfftfreq(count, 1 / RATE)
    spectrum *= np.exp(-0.5 * (np.log(np.maximum(freqs, 1) / np.sqrt(low * high)) / np.log(np.sqrt(high / low))) ** 2)
    out = np.fft.irfft(spectrum, count)
    return out / (np.max(np.abs(out)) + 1e-9)


def fade(x, start=0.01, end=0.05):
    a = int(start * RATE)
    b = int(end * RATE)
    x = x.copy()
    if a > 0:
        x[:a] *= np.linspace(0, 1, a)
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def loopable(x, overlap=1.0):
    """Blends the end of a sound into its start so it can repeat without a click."""
    n = int(overlap * RATE)
    head, tail = x[:n], x[-n:]
    ramp = np.linspace(0, 1, n)
    body = x[n:-n]
    return np.concatenate([tail * (1 - ramp) + head * ramp, body])


def save(name, x, peak=0.9, ogg=False):
    x = np.asarray(x, dtype=np.float64)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    data = (x * 32767).astype("<i2")
    channels = 1 if data.ndim == 1 else data.shape[1]
    wav_path = os.path.join(OUT, name + ".wav")
    with wave.open(wav_path, "wb") as f:
        f.setnchannels(channels)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())
    if ogg:
        ogg_path = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "4",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", ogg_path], check=True)
        os.remove(wav_path)


# ----------------------------------------------------------------- instruments

def pluck(freq, length, bright=0.5, random=rng):
    """A plucked string (the Karplus-Strong model): a burst of noise going
    round and round a short delay, losing its high tones a little each time."""
    period = int(RATE / freq)
    table = random.uniform(-1, 1, period)
    table = np.convolve(table, np.ones(3) / 3, mode="same") if bright < 0.7 else table
    count = int(length * RATE)
    out = np.empty(count)
    keep = 0.994 if freq > 150 else 0.997
    for start in range(0, count, period):
        chunk = min(period, count - start)
        out[start:start + chunk] = table[:chunk]
        table = keep * 0.5 * (table + np.roll(table, 1))
    return out * np.exp(-seconds(length) * (1.5 if freq < 150 else 2.5))


def drum_low(length=0.5):
    """The deep stroke of a frame drum ("doum")."""
    t = seconds(length)
    tone = np.sin(2 * np.pi * (55 * t + 30 * (1 - np.exp(-t * 30)) / 30))
    return (tone * np.exp(-t * 9) + 0.3 * shaped_noise(length, 200, 2000) * np.exp(-t * 60))


def drum_high(length=0.18, pitch=1.0):
    """The sharp rim stroke of a frame drum ("tek")."""
    t = seconds(length)
    return shaped_noise(length, 900 * pitch, 5000 * pitch) * np.exp(-t * 45) \
        + 0.4 * np.sin(2 * np.pi * 330 * pitch * t) * np.exp(-t * 35)


def flute(freq, length, breath=0.25, random=rng):
    """A reed flute: a nearly pure tone with a slow waver and a little breath."""
    t = seconds(length)
    waver = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(t * 3, 1)
    phase = 2 * np.pi * np.cumsum(freq * waver) / RATE
    tone = np.sin(phase) + 0.25 * np.sin(2 * phase) + 0.08 * np.sin(3 * phase)
    air = shaped_noise(length, freq * 1.5, freq * 6, random) * breath
    envelope = np.minimum(t / 0.08, 1) * np.minimum((length - t) / 0.15, 1)
    return (tone + air) * np.clip(envelope, 0, 1)


def strings(freq, length, tremble=0.0):
    """Bowed low strings: a few slightly mistuned tones with their overtones."""
    t = seconds(length)
    out = np.zeros_like(t)
    for detune in (0.996, 1.0, 1.005):
        for harmonic in range(1, 7):
            out += np.sin(2 * np.pi * freq * detune * harmonic * t + harmonic) / harmonic ** 1.3
    envelope = np.minimum(t / 0.12, 1) * np.minimum((length - t) / 0.2, 1)
    if tremble > 0:
        envelope = envelope * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * tremble * t)))
    return out * np.clip(envelope, 0, 1)


def place(track, sound, at, volume=1.0):
    start = int(at * RATE)
    end = min(start + len(sound), len(track))
    if end > start:
        track[start:end] += sound[:end - start] * volume


def stereo(left, right):
    return np.stack([left, right], axis=1)


# ------------------------------------------------------------------- soundtrack
# The scale is D Hijaz (D, E flat, F sharp, G, A, B flat, C), a mode heard all
# over the eastern Mediterranean. The beat is the "maqsum" pattern of the
# frame drum: deep, sharp, -, sharp, deep, -, sharp, -.

D2 = 73.42
SCALE = [0, 1, 4, 5, 7, 8, 10]


def note(step, octave=0):
    """Pitch of a step of the scale (0 = D), in Hz, counted from the D below middle C."""
    return D2 * 2 * 2 ** (octave + (step // 7)) * 2 ** (SCALE[step % 7] / 12)


BEAT = 60 / 96
BARS = 16
LENGTH = BARS * 4 * BEAT


def soundtrack():
    random = np.random.default_rng(1)
    n = int(LENGTH * RATE)
    calm = np.zeros(n)
    low = np.zeros(n)
    high = np.zeros(n)
    # A drone on the low D under everything.
    drone = strings(D2, LENGTH + 2)[:n] * 0.5 + strings(D2 * 1.5, LENGTH + 2)[:n] * 0.2
    drone = loopable(np.concatenate([drone, drone[:RATE]]), 1.0)[:n]
    calm += drone * 0.35
    low += drone * 0.3
    high += drone * 0.25
    # Calm: a slow flute tune over the drone, with a few plucked notes.
    tune = [(0, 4, 3), (4, 1, 1), (5, 2, 2), (4, 2, 3), (2, 4, 4), (1, 1, 2), (0, 4, 5),
            (4, 3, 4), (5, 2, 5), (6, 2, 4), (4, 4, 3), (2, 2, 2), (1, 1.5, 1), (0, 5, 0)]
    at = 2 * BEAT
    for _, beats, step in tune:
        place(calm, flute(note(step, 1), beats * BEAT * 0.95, 0.3, random), at, 0.5)
        at += beats * BEAT
        if at >= LENGTH - 4 * BEAT:
            break
    for bar in range(BARS):
        for beat, step in ((0, 0), (2.5, 4), (3.5, 2 if bar % 2 else 1)):
            place(calm, pluck(note(step, 0), 2.5, 0.4, random), (bar * 4 + beat) * BEAT, 0.5)
    # Storm, low layer: the drum pattern, quietly, and a restless plucked figure.
    riff = [0, 4, 1, 4, 0, 4, 2, 1]
    for bar in range(BARS):
        start = bar * 4 * BEAT
        for eighth, stroke in enumerate("DT.TD.T."):
            when = start + eighth * BEAT / 2
            if stroke == "D":
                place(low, drum_low(), when, 0.9)
                place(high, drum_low(), when, 1.2)
            elif stroke == "T":
                place(low, drum_high(), when, 0.45)
                place(high, drum_high(), when, 0.7)
        shift = 3 if bar % 8 in (4, 5) else 0
        for eighth, step in enumerate(riff):
            place(low, pluck(note(step + shift, 0), 0.6, 0.6, random), start + eighth * BEAT / 2, 0.55)
            place(high, pluck(note(step + shift, 0), 0.6, 0.8, random), start + eighth * BEAT / 2, 0.45)
    # Storm, high layer: fast rim strokes, a pounding low string figure that keeps
    # leaning on the dark E flat, and an urgent high flute call.
    for bar in range(BARS):
        start = bar * 4 * BEAT
        for sixteenth in range(16):
            if sixteenth % 4 != 0:
                place(high, drum_high(0.1, 1.4), start + sixteenth * BEAT / 4, 0.22 + 0.1 * (sixteenth % 2))
        root = 1 if bar % 4 == 3 else 0
        for beat in range(4):
            place(high, strings(note(root, -1), BEAT * 0.9, 12), start + beat * BEAT, 0.55)
        if bar % 4 in (1, 3):
            for i, step in enumerate((7, 8, 7, 5, 4)):
                place(high, flute(note(step, 1), BEAT * 0.5, 0.4, random), start + i * BEAT * 0.5, 0.4)
    for name, track, lift in (("music_calm", calm, 1.0), ("music_storm", low, 1.0), ("music_storm_high", high, 1.0)):
        wide = np.roll(track, int(0.012 * RATE))
        save(name, stereo(track, 0.85 * track + 0.15 * wide) * lift, 0.8, ogg=True)


# ------------------------------------------------------------- weather and sea

def weather():
    random = np.random.default_rng(2)
    # Wind: a hollow moan that rises and falls.
    length = 14.0
    t = seconds(length + 1)
    gust = 0.6 + 0.4 * np.sin(2 * np.pi * t / 7.0) * np.sin(2 * np.pi * t / 3.1 + 1)
    moan = shaped_noise(length + 1, 180, 700, random) * gust + 0.5 * shaped_noise(length + 1, 500, 1600, random) * gust ** 2
    save("wind", loopable(moan), 0.8, ogg=True)
    # Rain: a steady hiss with countless small drops.
    length = 9.0
    hiss = shaped_noise(length + 1, 2500, 9000, random)
    drops = np.zeros(int((length + 1) * RATE))
    for _ in range(900):
        place(drops, shaped_noise(0.012, 1500, 6000, random) * np.exp(-seconds(0.012) * 300),
              random.uniform(0, length + 0.9), random.uniform(0.2, 1.0))
    save("rain", loopable(hiss * 0.6 + drops * 0.8), 0.7, ogg=True)
    # Waves: slow swells of deep rushing water against the hull.
    length = 12.0
    t = seconds(length + 1)
    swell = (0.5 + 0.5 * np.sin(2 * np.pi * t / 4.0 - 1)) ** 2
    rush = shaped_noise(length + 1, 90, 900, random) * (0.35 + 0.65 * swell) \
        + 0.4 * shaped_noise(length + 1, 1200, 5000, random) * swell ** 3
    save("waves", loopable(rush), 0.8, ogg=True)
    # Thunder: a crack and a long rolling rumble, three different ones.
    for i in range(3):
        length = 3.5 + i * 0.6
        t = seconds(length)
        roll = shaped_noise(length, 30, 160, random) * np.exp(-t * (1.1 - i * 0.2)) \
            * (0.7 + 0.3 * np.sin(2 * np.pi * t * (3 + i)))
        crack = shaped_noise(length, 300, 3000, random) * np.exp(-t * 14)
        save("thunder%d" % (i + 1), fade(roll + crack * (0.8 - i * 0.25), 0.002, 0.5))
    # A big wave breaking over the boat.
    t = seconds(2.2)
    crash = shaped_noise(2.2, 150, 4000, random) * np.minimum(t / 0.15, 1) * np.exp(-np.maximum(t - 0.15, 0) * 2.2)
    save("wave_crash", fade(crash, 0.01, 0.3))


# ---------------------------------------------------------------- things on board

def things():
    random = np.random.default_rng(3)
    # A scoop of water thrown overboard.
    t = seconds(0.45)
    slosh = shaped_noise(0.45, 400, 3500, random) * np.minimum(t / 0.03, 1) * np.exp(-t * 9)
    plop = np.sin(2 * np.pi * (300 * t - 250 * t ** 2)) * np.exp(-t * 18) * 0.5
    save("splash", fade(slosh + plop, 0.003, 0.05))
    # Someone going over the side.
    t = seconds(1.3)
    big = shaped_noise(1.3, 120, 3000, random) * np.minimum(t / 0.05, 1) * np.exp(-t * 3.5) \
        + np.sin(2 * np.pi * (140 * t - 50 * t ** 2)) * np.exp(-t * 8)
    save("splash_big", fade(big, 0.003, 0.2))
    # Hammering a patch into place, and the last blow that seats it.
    knock = lambda pitch: (np.sin(2 * np.pi * pitch * seconds(0.12)) * np.exp(-seconds(0.12) * 60)
                           + 0.6 * shaped_noise(0.12, 800, 4000, random) * np.exp(-seconds(0.12) * 90))
    save("hammer", fade(knock(420), 0.001, 0.02))
    done = np.zeros(int(0.5 * RATE))
    place(done, knock(380), 0.0)
    place(done, knock(520), 0.13)
    save("patch_done", done)
    # A rope pulled tight: a short rising creak.
    t = seconds(0.5)
    creak = np.sign(np.sin(2 * np.pi * np.cumsum(60 + 80 * t / 0.5) / RATE)) * shaped_noise(0.5, 500, 2500, random)
    save("rope", fade(creak * np.minimum(t / 0.05, 1), 0.005, 0.1))
    # The hull timbers groaning as the boat leans.
    t = seconds(1.1)
    groan = np.sin(2 * np.pi * np.cumsum(95 + 25 * np.sin(2 * np.pi * t * 1.3)) / RATE) \
        * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 31 * t))) * shaped_noise(1.1, 150, 900, random)
    save("creak", fade(groan, 0.1, 0.3))
    # A heavy clay jar striking wood or a sailor.
    t = seconds(0.35)
    thud = np.sin(2 * np.pi * (110 * t - 60 * t ** 2)) * np.exp(-t * 16) + 0.5 * shaped_noise(0.35, 300, 1500, random) * np.exp(-t * 40)
    save("thud", fade(thud, 0.001, 0.05))
    # The jar rolling over the planks (repeats while it rolls).
    length = 2.0
    t = seconds(length + 1)
    rumble = shaped_noise(length + 1, 60, 400, random) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t))
    save("rolling", loopable(rumble), 0.8, ogg=True)
    # A loose sail cracking in the wind (repeats while the sail is out).
    length = 3.0
    snap = np.zeros(int((length + 1) * RATE))
    for when in np.arange(0, length + 0.8, 0.27):
        burst = shaped_noise(0.2, 200, 2500, random) * np.exp(-seconds(0.2) * 22)
        place(snap, burst, when + random.uniform(0, 0.08), random.uniform(0.5, 1.0))
    save("sail_flap", loopable(snap, 0.5), 0.8, ogg=True)
    # Water spraying in through a hole (repeats while a leak is open).
    length = 3.0
    spray = shaped_noise(length + 1, 1500, 7000, random) * (0.8 + 0.2 * np.sin(2 * np.pi * seconds(length + 1) * 6))
    save("leak", loopable(spray, 0.5), 0.6, ogg=True)
    # The boat going down: a long sinking groan and bubbles.
    t = seconds(3.5)
    down = np.sin(2 * np.pi * np.cumsum(90 - 18 * t) / RATE) * np.exp(-t * 0.5) * 0.6
    for _ in range(40):
        size = random.uniform(300, 900)
        place(down, np.sin(2 * np.pi * np.cumsum(size + size * 3 * seconds(0.06)) / RATE) * np.exp(-seconds(0.06) * 40),
              random.uniform(0.3, 3.3), 0.35)
    save("sinking", fade(down, 0.05, 0.8))
    # The calm: a soft, wide chord that blooms and fades.
    t = seconds(6.0)
    chord = sum(np.sin(2 * np.pi * f * t + i) / (1 + i * 0.3) for i, f in enumerate((146.8, 220.0, 293.7, 370.0, 440.0, 587.3)))
    bloom = np.minimum(t / 1.5, 1) * np.exp(-np.maximum(t - 2.0, 0) * 0.7)
    save("calm_chord", fade(chord * bloom, 0.05, 1.0), 0.7)
    # Each new storm level: one deep stroke of a great drum.
    save("level_drum", fade(drum_low(0.9) + 0.3 * strings(D2, 0.9), 0.001, 0.3))


# --------------------------------------------------------------------- voices
# A voice is a buzz from the throat (a tone with many overtones) shaped by
# the mouth, which makes some overtones loud: each vowel has its own two or
# three loud bands. Four sailors get four throats: different pitch, different
# roughness, different speed. The shouts have no words; the words are shown
# above the sailors' heads.

VOWELS = {"a": (750, 1200, 2600), "e": (480, 1900, 2600), "i": (300, 2300, 3000),
          "o": (500, 900, 2500), "u": (330, 800, 2300)}
THROATS = [  # pitch in Hz, roughness, speed, breath
    (128, 0.02, 1.00, 0.10),   # red: steady middle voice
    (96, 0.05, 0.85, 0.16),    # green: deep and gruff
    (172, 0.01, 1.20, 0.07),   # yellow: young and quick
    (146, 0.09, 0.95, 0.22),   # purple: hoarse old salt
]


def syllable(pitch, vowel, length, bend, rough, breath, random):
    t = seconds(length)
    line = pitch * (1 + bend * (t / length - 0.3)) * (1 + rough * np.sin(2 * np.pi * 27 * t))
    phase = 2 * np.pi * np.cumsum(line) / RATE
    out = np.zeros_like(t)
    for harmonic in range(1, int(4200 / pitch)):
        f = harmonic * pitch
        loud = sum(np.exp(-0.5 * ((f - band) / (90 + band * 0.07)) ** 2) / (1 + i * 0.6)
                   for i, band in enumerate(VOWELS[vowel]))
        out += np.sin(harmonic * phase) * (loud + 0.02) / harmonic ** 0.35
    out += breath * shaped_noise(length, 1200, 5000, random) * np.max(np.abs(out))
    envelope = np.minimum(t / 0.025, 1) * np.minimum((length - t) / 0.06, 1)
    return out * np.clip(envelope, 0, 1)


SHOUTS = {  # what kind of shout: (vowel, length in s, rise or fall of the pitch, how much higher than normal)
    "call": [("e", 0.16, 0.2, 1.25), ("a", 0.30, -0.25, 1.4)],                      # "Bail!", "A leak!"
    "alarm": [("i", 0.14, 0.3, 1.5), ("a", 0.18, 0.1, 1.7), ("i", 0.34, -0.3, 1.8)],  # "We're sinking!"
    "help": [("e", 0.5, -0.2, 1.9)],                                                 # "Help!"
    "ouch": [("o", 0.1, 0.6, 1.6), ("u", 0.22, -0.5, 1.2)],                          # "Ouch!"
    "whoa": [("o", 0.2, 0.5, 1.2), ("a", 0.4, -0.4, 1.7)],                           # "Whoa!"
    "steer": [("a", 0.14, 0.1, 1.3), ("i", 0.14, 0.2, 1.45), ("i", 0.3, -0.2, 1.6)],  # "Somebody steer!"
    "heave": [("e", 0.12, 0.3, 1.1), ("o", 0.28, -0.3, 1.0)],                        # hauling on a rope
}


def voices():
    for who, (pitch, rough, speed, breath) in enumerate(THROATS):
        random = np.random.default_rng(100 + who)
        for kind, parts in SHOUTS.items():
            out = np.zeros(0)
            for vowel, length, bend, lift in parts:
                out = np.concatenate([out, syllable(pitch * lift, vowel, length / speed, bend, rough, breath, random),
                                      np.zeros(int(0.02 * RATE))])
            save("voice%d_%s" % (who + 1, kind), out, 0.85)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    soundtrack()
    weather()
    things()
    # The sailors' voices are spoken lines made by tools/make_voices.py. The wordless
    # shouts built by voices() above are no longer used.
    print("wrote", len(os.listdir(OUT)), "files to", OUT)
