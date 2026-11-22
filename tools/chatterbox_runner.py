"""Runs the Chatterbox speech model (MIT licence) directly, without its usual
helper programs: splits a line of text into the pieces the model knows, lets
the model produce speech piece by piece in the voice of a short example
clip, and turns the result into sound. Used by make_voices.py. The model
files (about 3.3 GB) are downloaded on first use into .audio_sources/."""
import json, subprocess, numpy as np, onnxruntime as ort, os, sys
HERE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), ".audio_sources", "chatterbox")
RATE = 24000
START_SPEECH, STOP_SPEECH = 6561, 6562

class Chatter:
    def __init__(self, folder=HERE):
        os.makedirs(folder, exist_ok=True)
        import urllib.request
        hub = "https://huggingface.co/onnx-community/chatterbox-ONNX/resolve/main/"
        needed = ["tokenizer.json"] + ["onnx/" + part + ending for part in
                  ("speech_encoder", "embed_tokens", "language_model", "conditional_decoder")
                  for ending in (".onnx", ".onnx_data")]
        for name in needed:
            path = os.path.join(folder, os.path.basename(name))
            if not os.path.exists(path):
                print("downloading", name)
                urllib.request.urlretrieve(hub + name, path)
        t = json.load(open(os.path.join(folder, "tokenizer.json"), encoding="utf-8"))
        self.vocab = t["model"]["vocab"]
        self.ranks = {tuple(m.split(" ")) if isinstance(m, str) else tuple(m): i for i, m in enumerate(t["model"]["merges"])}
        self.added = {a["content"]: a["id"] for a in t["added_tokens"]}
        opts = ort.SessionOptions()
        self.encoder = ort.InferenceSession(os.path.join(folder, "speech_encoder.onnx"), opts, providers=["CPUExecutionProvider"])
        self.embed = ort.InferenceSession(os.path.join(folder, "embed_tokens.onnx"), opts, providers=["CPUExecutionProvider"])
        self.llm = ort.InferenceSession(os.path.join(folder, "language_model.onnx"), opts, providers=["CPUExecutionProvider"])
        self.decoder = ort.InferenceSession(os.path.join(folder, "conditional_decoder.onnx"), opts, providers=["CPUExecutionProvider"])
        self.voices = {}

    def tokens(self, text):
        text = " ".join(text.split())
        pieces = []
        # special words like [gasp] stay whole; everything else is split by the merge rules
        i = 0
        chunk = ""
        out = []
        def flush(chunk):
            parts = list(chunk)
            while len(parts) > 1:
                best = min(((self.ranks.get((parts[k], parts[k + 1]), 1e9), k) for k in range(len(parts) - 1)))
                if best[0] >= 1e9:
                    break
                k = best[1]
                parts[k:k + 2] = [parts[k] + parts[k + 1]]
            return [self.vocab.get(p, self.vocab["[UNK]"]) for p in parts]
        while i < len(text):
            if text[i] == "[" and "]" in text[i:]:
                word = text[i:text.index("]", i) + 1]
                if word in self.added:
                    out += flush(chunk); chunk = ""; out.append(self.added[word]); i += len(word); continue
            chunk += text[i]; i += 1
        out += flush(chunk)
        a = self.added
        return [a["[EXAGGERATION]"], a["[START]"]] + out + [a["[STOP]"], a["[START_SPEECH]"], a["[START_SPEECH]"]]

    def voice(self, path):
        if path not in self.voices:
            raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"],
                                 capture_output=True, check=True).stdout
            audio = np.frombuffer(raw, dtype="<f4")[np.newaxis, :].astype(np.float32)
            self.voices[path] = self.encoder.run(None, {"audio_values": audio})
        return self.voices[path]

    def say(self, text, voice_path, exaggeration=0.5, temperature=0.8, seed=0, max_tokens=220, penalty=1.2):
        rng = np.random.default_rng(seed)
        cond_emb, prompt_token, x_vector, prompt_feat = self.voice(voice_path)
        ids = np.array([self.tokens(text)], dtype=np.int64)
        pos = np.where(ids >= START_SPEECH, 0, np.arange(ids.shape[1])[np.newaxis, :] - 1)
        feed = {"input_ids": ids, "position_ids": pos, "exaggeration": np.array([exaggeration], dtype=np.float32)}
        embeds = np.concatenate((cond_emb, self.embed.run(None, feed)[0]), axis=1)
        past = {i.name: np.zeros([1, 16, 0, 64], dtype=np.float32) for i in self.llm.get_inputs() if i.name.startswith("past_key_values")}
        mask = np.ones((1, embeds.shape[1]), dtype=np.int64)
        made = [START_SPEECH]
        for step in range(max_tokens):
            logits, *present = self.llm.run(None, dict(inputs_embeds=embeds, attention_mask=mask, **past))
            logits = logits[0, -1, :].astype(np.float64)
            seen = np.array(sorted(set(made)))
            logits[seen] = np.where(logits[seen] < 0, logits[seen] * penalty, logits[seen] / penalty)
            if temperature <= 0:
                nxt = int(np.argmax(logits))
            else:
                p = np.exp((logits - logits.max()) / temperature); p /= p.sum()
                # keep only the likeliest tokens (top 95% of the probability)
                order = np.argsort(p)[::-1]; keep = order[:max(1, int(np.searchsorted(np.cumsum(p[order]), 0.95)) + 1)]
                q = np.zeros_like(p); q[keep] = p[keep]; q /= q.sum()
                nxt = int(rng.choice(len(q), p=q))
            made.append(nxt)
            if nxt == STOP_SPEECH:
                break
            embeds = self.embed.run(None, {"input_ids": np.array([[nxt]], dtype=np.int64),
                                           "position_ids": np.array([[step + 1]], dtype=np.int64),
                                           "exaggeration": np.array([exaggeration], dtype=np.float32)})[0]
            mask = np.concatenate([mask, np.ones((1, 1), dtype=np.int64)], axis=1)
            for j, key in enumerate(past):
                past[key] = present[j]
        speech = np.array([made[1:-1] if made[-1] == STOP_SPEECH else made[1:]], dtype=np.int64)
        speech = np.concatenate([prompt_token, speech], axis=1)
        wav = self.decoder.run(None, {"speech_tokens": speech, "speaker_embeddings": x_vector, "speaker_features": prompt_feat})[0]
        return np.squeeze(wav).astype(np.float64), len(made)
