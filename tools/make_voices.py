#!/usr/bin/env python3
"""Makes the sailors' spoken shouts.

The speech model is Chatterbox (https://huggingface.co/ResembleAI/chatterbox,
free under the MIT licence), which can act: it has a dial for how much
emotion goes into a line. The owner chose the setting by ear from samples:
1.8, near the top, which sounds panicked. Each sailor has his own voice,
taken from a short example clip in tools/voice_refs/ (those clips were
themselves made with the Kokoro speech model, Apache 2.0 licence, so no
real person's voice is copied). Run it after the other two tools:

    python3 tools/make_voices.py

Needs numpy, onnxruntime, ffmpeg and access to huggingface.co. The model
(about 3.3 GB) is kept in .audio_sources/ and is not part of the repository.
Making all lines takes about ten minutes without a graphics card.
"""
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import RATE, OUT, save, fade  # noqa: E402
import chatterbox_runner  # noqa: E402

PANIC = 1.8        # the emotion dial for the sailors (0.5 is a normal reading, 2.0 the most)
CALM = 0.35        # and for Jesus
REFS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "voice_refs")
SAILORS = ["red", "green", "yellow", "purple"]
# Everything a sailor can shout. These must match the texts in scripts/tuning.gd.
LINES = ["Bail!", "A leak!", "Hold on!", "Water!", "We're sinking!", "HELP!", "Wake him!", "We're going down!",
         "Somebody steer!", "Help! Man overboard!", "Ouch!", "Whoa!", "Heave!", "The sail!"]
PEACE = ("purple", "Peace! Be still.")


def slug(text):
    """The file name for a line: its letters in lower case, words joined by _."""
    words = "".join(c.lower() if c.isalpha() else " " for c in text).split()
    return "_".join(words)


def to_game_rate(sound):
    length = int(len(sound) * RATE / chatterbox_runner.RATE)
    return np.interp(np.linspace(0, len(sound) - 1, length), np.arange(len(sound)), sound)


def trim(sound, quiet=0.03):
    loud = np.where(np.abs(sound) > quiet * np.max(np.abs(sound)))[0]
    return sound[max(loud[0] - 300, 0):loud[-1] + 1500]


def best_take(model, text, voice, emotion):
    """The model makes each line a little differently every time, and now and
    then it rambles on. Up to four takes are made; the first one of a sensible
    length is kept, or else the shortest."""
    limit = 1.2 + 0.09 * len(text)
    shortest = None
    for take in (1, 2, 3, 4):
        sound, _ = model.say(text, voice, exaggeration=emotion, seed=take)
        sound = trim(sound)
        if shortest is None or len(sound) < len(shortest):
            shortest = sound
        if len(sound) / chatterbox_runner.RATE <= limit:
            return sound
    return shortest


def main():
    for old in os.listdir(OUT):
        if old.startswith("voice"):
            os.remove(os.path.join(OUT, old))
    model = chatterbox_runner.Chatter()
    lengths = []
    for number, name in enumerate(SAILORS):
        voice = os.path.join(REFS, name + ".wav")
        for text in LINES:
            sound = to_game_rate(best_take(model, text, voice, PANIC))
            lengths.append(len(sound) / RATE)
            save("voice%d_%s" % (number + 1, slug(text)), fade(sound, 0.005, 0.04), 0.85)
    sound = to_game_rate(best_take(model, PEACE[1], os.path.join(REFS, PEACE[0] + ".wav"), CALM))
    save("voice_peace", fade(sound, 0.01, 0.1), 0.8)
    # Put the voices into the list of sources (tools/fetch_recordings.py writes the rest of it).
    sources = os.path.join(OUT, "SOURCES.md")
    text = open(sources, encoding="utf-8").read() if os.path.exists(sources) else "# Where the sounds come from\n"
    text = text.split("\n## Voices")[0].rstrip("\n") + "\n"
    text += ("\n## Voices\n\n"
             "The sailors' shouts and the words of Jesus are spoken by the Chatterbox speech model\n"
             "(https://huggingface.co/ResembleAI/chatterbox, MIT licence), made by `tools/make_voices.py`.\n"
             "Each sailor's voice comes from a short example clip in `tools/voice_refs/`. Those clips\n"
             "were made with the Kokoro speech model (https://huggingface.co/hexgrad/Kokoro-82M,\n"
             "Apache 2.0 licence), so no real person's voice is copied.\n")
    open(sources, "w", encoding="utf-8").write(text)
    print("made %d spoken lines, %.1f to %.1f seconds long" % (len(lengths) + 1, min(lengths), max(lengths)))


if __name__ == "__main__":
    main()
