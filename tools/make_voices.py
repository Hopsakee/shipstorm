#!/usr/bin/env python3
"""Makes the sailors' spoken shouts with four computer voices.

The voices are four public-domain / CC0 voices from the Piper collection
(https://huggingface.co/rhasspy/piper-voices): Joe, Norman, John and Bryce.
Each sailor gets one. The pronunciation of every line is written out by
hand below in phonetic letters, because the program that normally works it
out is not available here. Run it after tools/make_audio.py:

    python3 tools/make_voices.py

Needs numpy, onnxruntime, ffmpeg and access to huggingface.co. The voice
files (about 60 MB each) are kept in .audio_sources/ and are not part of the
repository.
"""
import json
import os
import sys
import urllib.request
import numpy as np
import onnxruntime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import RATE, OUT, save, fade  # noqa: E402

HUB = "https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US/%s/medium/en_US-%s-medium.%s"
# sailor: (voice, how slowly he speaks, how much his pitch is raised for shouting)
SAILORS = [("joe", 0.95, 1.06), ("norman", 1.05, 1.0), ("bryce", 0.85, 1.12), ("john", 1.0, 1.03)]
# What is shouted, and how it is pronounced (International Phonetic Alphabet, American English).
LINES = {
    "Bail!": "bˈeɪl!",
    "A leak!": "ɐ lˈiːk!",
    "Hold on!": "hˈoʊld ˈɑːn!",
    "Water!": "wˈɔːɾɚ!",
    "We're sinking!": "wɪɹ sˈɪŋkɪŋ!",
    "HELP!": "hˈɛlp!",
    "Wake him!": "wˈeɪk hɪm!",
    "We're going down!": "wɪɹ ɡˌoʊɪŋ dˈaʊn!",
    "Somebody steer!": "sˈʌmbɑːdi stˈɪɹ!",
    "Help! Man overboard!": "hˈɛlp! mˈæn ˈoʊvɚbˌoːɹd!",
    "Ouch!": "ˈaʊtʃ!",
    "Whoa!": "wˈoʊ!",
    "Heave!": "hˈiːv!",
    "The sail!": "ðə sˈeɪl!",
}
# Jesus speaks once, slowly, in the calmest of the voices.
PEACE = ("norman", 1.35, "pˈiːs! bˈiː stˈɪl.")


def slug(text):
    """The file name for a line: its letters in lower case, words joined by _."""
    words = "".join(c.lower() if c.isalpha() else " " for c in text).split()
    return "_".join(words)


def voice(name, folder):
    paths = []
    for ending in ("onnx", "onnx.json"):
        path = os.path.join(folder, "%s.%s" % (name, ending))
        if not os.path.exists(path):
            urllib.request.urlretrieve(HUB % (name, name, ending), path)
        paths.append(path)
    settings = json.load(open(paths[1], encoding="utf-8"))
    return onnxruntime.InferenceSession(paths[0], providers=["CPUExecutionProvider"]), settings


def speak(session, settings, phonetic, slowness):
    letters = settings["phoneme_id_map"]
    missing = [c for c in phonetic if c not in letters]
    if missing:
        raise SystemExit("this voice does not know the sounds %s" % missing)
    ids = list(letters["^"])
    for c in phonetic:
        ids += letters["_"] + letters[c]
    ids += letters["_"] + letters["$"]
    how = settings["inference"]
    sound = session.run(None, {
        "input": np.array([ids], dtype=np.int64),
        "input_lengths": np.array([len(ids)], dtype=np.int64),
        "scales": np.array([how["noise_scale"], how["length_scale"] * slowness, how["noise_w"]], dtype=np.float32),
    })[0].squeeze()
    return sound.astype(np.float64), settings["audio"]["sample_rate"]


def to_game_rate(sound, rate, lift=1.0):
    """Brings the sound to the game's sample rate. `lift` above 1 plays it a
    little faster and higher, which makes speech sound more like shouting."""
    length = int(len(sound) * RATE / (rate * lift))
    return np.interp(np.linspace(0, len(sound) - 1, length), np.arange(len(sound)), sound)


def trim(sound, quiet=0.02):
    loud = np.where(np.abs(sound) > quiet * np.max(np.abs(sound)))[0]
    return sound[max(loud[0] - 300, 0):loud[-1] + 1500]


def main():
    folder = os.path.join(os.path.dirname(OUT), ".audio_sources")
    os.makedirs(folder, exist_ok=True)
    for old in os.listdir(OUT):
        if old.startswith("voice"):
            os.remove(os.path.join(OUT, old))
    for number, (name, slowness, lift) in enumerate(SAILORS):
        session, settings = voice(name, folder)
        for text, phonetic in LINES.items():
            sound, rate = speak(session, settings, phonetic, slowness)
            # A touch of overdrive: shouting, not reading aloud.
            shouted = np.tanh(trim(to_game_rate(sound, rate, lift)) * 3.0 / np.max(np.abs(sound)))
            save("voice%d_%s" % (number + 1, slug(text)), fade(shouted, 0.005, 0.04), 0.85)
    session, settings = voice(PEACE[0], folder)
    sound, rate = speak(session, settings, PEACE[2], PEACE[1])
    save("voice_peace", fade(trim(to_game_rate(sound, rate, 0.94)), 0.01, 0.1), 0.8)
    # Add the voices to the list of sources (tools/fetch_recordings.py writes the rest of it).
    sources = os.path.join(OUT, "SOURCES.md")
    text = open(sources, encoding="utf-8").read() if os.path.exists(sources) else "# Where the sounds come from\n"
    if "## Voices" not in text:
        text += ("\n## Voices\n\n"
                 "The sailors' shouts and the words of Jesus are spoken by computer voices from the Piper\n"
                 "collection (https://huggingface.co/rhasspy/piper-voices), made by `tools/make_voices.py`.\n"
                 "The four voices used were trained on public-domain or CC0 recordings.\n\n"
                 "| Sailor | Voice | Licence of its recordings |\n|---|---|---|\n"
                 "| Red | en_US-joe-medium | CC0 |\n"
                 "| Green, and Jesus | en_US-norman-medium | Public domain (LibriVox) |\n"
                 "| Yellow | en_US-bryce-medium | Public domain |\n"
                 "| Purple | en_US-john-medium | Public domain (LibriVox) |\n")
        open(sources, "w", encoding="utf-8").write(text)
    print("made", len(SAILORS) * len(LINES) + 1, "spoken lines")


if __name__ == "__main__":
    main()
