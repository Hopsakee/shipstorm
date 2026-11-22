#!/usr/bin/env python3
"""Replaces the computed weather and work sounds by real recordings.

Run tools/make_audio.py first; then this script downloads a handful of
public-domain / CC0 recordings from Wikimedia Commons, cuts the useful part
out of each, and writes it over the computed sound of the same name in
audio/. The pieces are chosen by measurement, not by ear: the steadiest
stretch for something that repeats, the loudest moments for thunder and
splashes. Sources and licences are listed in audio/SOURCES.md.

    python3 tools/fetch_recordings.py

With --no-download it only uses recordings fetched on an earlier run.

Needs numpy, ffmpeg and access to upload.wikimedia.org.
"""
import os
import subprocess
import sys
import time
import urllib.request
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import RATE, OUT, save, fade, loopable  # noqa: E402

AGENT = "shipstorm-game-build/1.0 (private hobby project)"
BASE = "https://upload.wikimedia.org/wikipedia/commons/"
SOURCES = {  # name: (path on Commons, title, author, licence)
    "rain": ("0/0e/Rain_%281%29.ogg", "Rain (1).ogg", "ezwa", "Public domain"),
    "storm": ("b/bd/Storm_thunderbolts.ogg", "Storm thunderbolts.ogg", "stephan", "Public domain"),
    "shore": ("1/1f/Waves.ogg", "Waves.ogg", "Dsw4", "Public domain"),
    "gale": ("6/63/Killiney_Hill_Storm_Floris_20250804_1537.ogg", "Killiney Hill Storm Floris 20250804 1537.ogg", "Karlunun", "CC0"),
    "bath": ("8/83/Bathtub_water_splashes.ogg", "Bathtub water splashes.ogg", "gradha", "Public domain"),
    "knock": ("1/1c/Knocking_on_wood_or_door.ogg", "Knocking on wood or door.ogg", "stephan", "Public domain"),
    "casket": ("e/ec/Creaky_wooden_casket.ogg", "Creaky wooden casket.ogg", "stephan", "Public domain"),
    "tap": ("1/19/Faucet_water_into_sink.ogg", "Faucet water into sink.ogg", "stephan", "Public domain"),
    "barrel": ("c/c6/WWS_Woodenbarrel.ogg", "WWS Woodenbarrel.ogg", "Work With Sounds / La Fonderie", "CC BY 4.0"),
    "bubbles": ("4/4b/Water_bubbles_chortling.ogg", "Water bubbles chortling.ogg", "stephan", "Public domain"),
}
USED_FOR = {"rain": "rain.ogg", "storm": "thunder1.wav, thunder2.wav, thunder3.wav", "shore": "waves.ogg, wave_crash.wav",
            "gale": "wind.ogg", "bath": "splash.wav, splash_big.wav", "knock": "hammer.wav, patch_done.wav, thud.wav",
            "casket": "creak.wav", "tap": "leak.ogg", "barrel": "rolling.ogg", "bubbles": "sinking.wav"}


def fetch(name, folder):
    """Returns the recording as numbers, or None when it could not be downloaded
    (the server only allows a few downloads at a time; run the script again later)."""
    path = os.path.join(folder, name + ".src")
    if not os.path.exists(path) and "--no-download" in sys.argv:
        return None   # only use what has been downloaded before
    if not os.path.exists(path):
        # Ask politely: one file at a time, with pauses. The site often refuses the
        # original file but hands out its own mp3 copy, so both are tried, twice.
        place = SOURCES[name][0]
        addresses = [BASE + place, BASE + "transcoded/" + place + "/" + place.split("/")[-1] + ".mp3"]
        data = None
        for address in addresses + addresses:
            time.sleep(20)
            try:
                request = urllib.request.Request(address, headers={"User-Agent": AGENT})
                with urllib.request.urlopen(request, timeout=180) as reply:
                    data = reply.read()
                break
            except Exception as problem:
                print("  ", name, "refused for now (%s)" % problem)
        if data is None:
            print("  could not get", name, "now; keeping the sound that is there")
            return None
        with open(path, "wb") as f:
            f.write(data)
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "s16le", "-ac", "1", "-ar", str(RATE), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768


def loudness(x, window=0.25):
    """How loud the sound is in each stretch of `window` seconds."""
    n = int(window * RATE)
    count = len(x) // n
    return np.sqrt(np.mean(x[:count * n].reshape(count, n) ** 2, axis=1))


def band(x, low, high):
    spectrum = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    spectrum[(freqs < low) | (freqs > high)] = 0
    return np.fft.irfft(spectrum, len(x))


def steadiest(x, length):
    """The stretch of the recording whose loudness changes least: best for a sound that repeats."""
    levels = loudness(x)
    span = int(length / 0.25)
    best, best_score = 0, np.inf
    for start in range(0, max(len(levels) - span, 1)):
        part = levels[start:start + span]
        score = np.std(part) / (np.mean(part) + 1e-9) + (0.0 if np.mean(part) > 0.4 * np.median(levels) else 9)
        if score < best_score:
            best, best_score = start, score
    begin = int(best * 0.25 * RATE)
    return x[begin:begin + int(length * RATE)]


def loudest_moments(x, count, before, after, apart, cut_from=None):
    """The `count` loudest moments, at least `apart` seconds from each other.
    The moments are found in x; the pieces are cut from `cut_from` (x itself if not given)."""
    source = x if cut_from is None else cut_from
    levels = loudness(x, 0.1)
    order = np.argsort(levels)[::-1]
    chosen = []
    for index in order:
        if all(abs(index - other) * 0.1 >= apart for other in chosen):
            chosen.append(index)
        if len(chosen) == count:
            break
    pieces = []
    for index in sorted(chosen):
        begin = max(int((index * 0.1 - before) * RATE), 0)
        pieces.append(source[begin:begin + int((before + after) * RATE)])
    return pieces


def main():
    folder = os.path.join(os.path.dirname(OUT), ".audio_sources")
    os.makedirs(folder, exist_ok=True)
    used = []
    rain = fetch("rain", folder)
    if rain is not None:
        save("rain", loopable(steadiest(band(rain, 300, 12000), 12.0)), 0.7, ogg=True)
        used.append("rain")
    shore = fetch("shore", folder)
    if shore is not None:
        # Without the deepest rumble, which is wind on the microphone rather than water.
        save("waves", loopable(steadiest(band(shore, 120, 12000), 16.0), 1.5), 0.8, ogg=True)
        # A big wave breaking: the loudest moment of the same recording.
        save("wave_crash", fade(loudest_moments(band(shore, 120, 12000), 1, 0.3, 2.2, 1.0)[0], 0.05, 0.8))
        used.append("shore")
    gale = fetch("gale", folder)
    if gale is not None:
        save("wind", loopable(steadiest(band(gale, 120, 6000), 16.0), 1.5), 0.8, ogg=True)
        used.append("gale")
    storm = fetch("storm", folder)
    if storm is not None:
        # Thunder is found by its deep rumble, but the whole sound of that moment is kept.
        for i, piece in enumerate(loudest_moments(band(storm, 20, 250), 3, 0.4, 4.5, 8.0, cut_from=storm)):
            save("thunder%d" % (i + 1), fade(piece, 0.05, 1.5))
        used.append("storm")
    bath = fetch("bath", folder)
    if bath is not None:
        # Splashing is found where the hissing, watery pitches are loudest (not the bumps of the tub).
        watery = band(bath, 700, 12000)
        splashes = loudest_moments(watery, 2, 0.05, 0.6, 2.0)
        save("splash", fade(splashes[0][:int(0.5 * RATE)], 0.005, 0.15))
        save("splash_big", fade(np.concatenate([splashes[1], splashes[0]])[:int(1.2 * RATE)], 0.005, 0.3))
        used.append("bath")
    knock = fetch("knock", folder)
    if knock is not None:
        knocks = loudest_moments(knock, 2, 0.01, 0.18, 0.3)
        save("hammer", fade(knocks[0], 0.001, 0.05))
        save("patch_done", fade(np.concatenate([knocks[0], np.zeros(int(0.05 * RATE)), knocks[1]]), 0.001, 0.05))
        # A heavy jar hitting wood or a sailor: the same knock played slower, which makes it deeper.
        slow = np.interp(np.linspace(0, len(knocks[0]) - 1, int(len(knocks[0]) * 1.9)), np.arange(len(knocks[0])), knocks[0])
        save("thud", fade(slow, 0.001, 0.08))
        used.append("knock")
    tap = fetch("tap", folder)
    if tap is not None:
        save("leak", loopable(steadiest(band(tap, 200, 12000), 5.0), 0.7), 0.6, ogg=True)
        used.append("tap")
    barrel = fetch("barrel", folder)
    if barrel is not None:
        save("rolling", loopable(steadiest(barrel, 4.0), 0.6), 0.8, ogg=True)
        used.append("barrel")
    bubbles = fetch("bubbles", folder)
    if bubbles is not None:
        save("sinking", fade(steadiest(bubbles, 4.0), 0.1, 1.5))
        used.append("bubbles")
    casket = fetch("casket", folder)
    if casket is not None:
        save("creak", fade(casket, 0.01, 0.1))
        used.append("casket")
    # Keep the part about the voices, which tools/make_voices.py writes.
    sources = os.path.join(OUT, "SOURCES.md")
    voices = ""
    if os.path.exists(sources) and "\n## Voices" in open(sources, encoding="utf-8").read():
        voices = "\n## Voices" + open(sources, encoding="utf-8").read().split("\n## Voices")[1]
    with open(sources, "w", encoding="utf-8") as f:
        f.write("# Where the sounds come from\n\n"
                "Most sounds are made by `tools/make_audio.py` from arithmetic alone. These are cut from\n"
                "recordings on Wikimedia Commons by `tools/fetch_recordings.py`. All are in the public\n"
                "domain or CC0 and may be used freely, except where the licence says CC BY: that one\n"
                "requires naming its maker, which this list does.\n\n"
                "| Used for | Recording on Wikimedia Commons | By | Licence |\n|---|---|---|---|\n")
        for name in used:
            _, title, author, licence = SOURCES[name]
            f.write("| %s | [%s](https://commons.wikimedia.org/wiki/File:%s) | %s | %s |\n" % (
                USED_FOR[name], title, title.replace(" ", "_"), author, licence))
        f.write(voices)
    print("recordings used:", ", ".join(used) or "none")


if __name__ == "__main__":
    main()
