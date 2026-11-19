#!/usr/bin/env python3
"""Makes the sailors' spoken shouts with four computer voices.

The speech model is Kokoro (https://huggingface.co/hexgrad/Kokoro-82M, free
under the Apache 2.0 licence), run directly. Each sailor gets one of its
voices. The lines are spoken a quarter faster than normal and played very
slightly higher, which the owner picked by ear as the most urgent-sounding
without being unpleasant; nothing else is done to them. The pronunciation
of every line is written out by hand below in the phonetic letters the
model uses, because the program that normally works it out is not
available here. Run it after the other two tools:

    python3 tools/make_voices.py

Needs numpy, onnxruntime, ffmpeg and access to huggingface.co. The model
(about 325 MB) is kept in .audio_sources/ and is not part of the repository.
"""
import json
import os
import sys
import urllib.request
import numpy as np
import onnxruntime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import RATE, OUT, save, fade  # noqa: E402

HUB = "https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main/"
MODEL_RATE = 24000
SPEED = 1.25    # spoken this much faster than normal
LIFT = 1.06     # and played back this much faster and higher
# One voice per sailor: Red, Green, Yellow, Purple.
SAILORS = ["am_adam", "am_onyx", "am_puck", "bm_george"]
# What is shouted, and how it is pronounced. The letters are those of the
# International Phonetic Alphabet, with the model's own shorthand for some
# double vowels: A = "ay" as in bail, O = "oh" as in go, W = "ow" as in down,
# I = "eye". The mark before a syllable shows where the stress falls.
LINES = {
    "Bail!": "bˈAl!",
    "A leak!": "ɐ lˈik!",
    "Hold on!": "hˈOld ˈɑn!",
    "Water!": "wˈɔɾəɹ!",
    "We're sinking!": "wɪɹ sˈɪŋkɪŋ!",
    "HELP!": "hˈɛlp!",
    "Wake him!": "wˈAk hɪm!",
    "We're going down!": "wɪɹ ɡˈOɪŋ dˈWn!",
    "Somebody steer!": "sˈʌmbədi stˈɪɹ!",
    "Help! Man overboard!": "hˈɛlp! mˈæn ˈOvəɹbˌɔɹd!",
    "Ouch!": "ˈWʧ!",
    "Whoa!": "wˈO!",
    "Heave!": "hˈiv!",
    "The sail!": "ðə sˈAl!",
}
# Jesus speaks once, slowly and unhurried: (voice, speed, pronunciation).
PEACE = ("bm_george", 0.8, "pˈis. bˈi stˈɪl.")


def slug(text):
    """The file name for a line: its letters in lower case, words joined by _."""
    words = "".join(c.lower() if c.isalpha() else " " for c in text).split()
    return "_".join(words)


def get(folder, name, remote):
    path = os.path.join(folder, name)
    if not os.path.exists(path):
        urllib.request.urlretrieve(HUB + remote, path)
    return path


class Speaker:
    def __init__(self, folder):
        self.folder = folder
        self.letters = json.load(open(get(folder, "kokoro_tokenizer.json", "tokenizer.json"), encoding="utf-8"))["model"]["vocab"]
        self.model = onnxruntime.InferenceSession(get(folder, "kokoro.onnx", "onnx/model.onnx"),
                                                  providers=["CPUExecutionProvider"])

    def say(self, phonetic, voice, speed):
        missing = [c for c in phonetic if c not in self.letters]
        if missing:
            raise SystemExit("the model does not know the sounds %s" % missing)
        ids = [self.letters[c] for c in phonetic]
        # A voice is a table of "styles"; the model wants the one that fits the length of the line.
        table = np.fromfile(get(self.folder, "kokoro_%s.bin" % voice, "voices/%s.bin" % voice), dtype=np.float32).reshape(-1, 1, 256)
        sound = self.model.run(None, {"input_ids": np.array([[0] + ids + [0]], dtype=np.int64), "style": table[len(ids)],
                                      "speed": np.array([speed], dtype=np.float32)})[0].squeeze()
        return sound.astype(np.float64)


def to_game_rate(sound, lift=1.0):
    length = int(len(sound) * RATE / (MODEL_RATE * lift))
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
    speaker = Speaker(folder)
    for number, voice in enumerate(SAILORS):
        for text, phonetic in LINES.items():
            sound = trim(to_game_rate(speaker.say(phonetic, voice, SPEED), LIFT))
            save("voice%d_%s" % (number + 1, slug(text)), fade(sound, 0.005, 0.04), 0.85)
    sound = trim(to_game_rate(speaker.say(PEACE[2], PEACE[0], PEACE[1])))
    save("voice_peace", fade(sound, 0.01, 0.1), 0.8)
    # Put the voices into the list of sources (tools/fetch_recordings.py writes the rest of it).
    sources = os.path.join(OUT, "SOURCES.md")
    text = open(sources, encoding="utf-8").read() if os.path.exists(sources) else "# Where the sounds come from\n"
    text = text.split("\n## Voices")[0].rstrip("\n") + "\n"
    text += ("\n## Voices\n\n"
             "The sailors' shouts and the words of Jesus are spoken by the Kokoro speech model\n"
             "(https://huggingface.co/hexgrad/Kokoro-82M), which is free to use under the Apache 2.0\n"
             "licence, and made by `tools/make_voices.py`.\n\n"
             "| Who | Kokoro voice |\n|---|---|\n"
             "| Red | am_adam |\n| Green | am_onyx |\n| Yellow | am_puck |\n| Purple | bm_george |\n"
             "| Jesus | bm_george, spoken slowly |\n")
    open(sources, "w", encoding="utf-8").write(text)
    print("made", len(SAILORS) * len(LINES) + 1, "spoken lines")


if __name__ == "__main__":
    main()
