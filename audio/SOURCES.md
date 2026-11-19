# Where the sounds come from

Most sounds are made by `tools/make_audio.py` from arithmetic alone. These are cut from
recordings on Wikimedia Commons by `tools/fetch_recordings.py`. All are in the public
domain or CC0, so they may be used freely; the makers are named here out of courtesy.

| Used for | Recording on Wikimedia Commons | By | Licence |
|---|---|---|---|
| rain.ogg | [Rain (1).ogg](https://commons.wikimedia.org/wiki/File:Rain_(1).ogg) | ezwa | Public domain |
| waves.ogg | [Waves.ogg](https://commons.wikimedia.org/wiki/File:Waves.ogg) | Dsw4 | Public domain |
| wind.ogg | [Killiney Hill Storm Floris 20250804 1537.ogg](https://commons.wikimedia.org/wiki/File:Killiney_Hill_Storm_Floris_20250804_1537.ogg) | Karlunun | CC0 |
| thunder1.wav, thunder2.wav, thunder3.wav | [Storm thunderbolts.ogg](https://commons.wikimedia.org/wiki/File:Storm_thunderbolts.ogg) | stephan | Public domain |
| splash.wav, splash_big.wav | [Bathtub water splashes.ogg](https://commons.wikimedia.org/wiki/File:Bathtub_water_splashes.ogg) | gradha | Public domain |
| hammer.wav, patch_done.wav | [Knocking on wood or door.ogg](https://commons.wikimedia.org/wiki/File:Knocking_on_wood_or_door.ogg) | stephan | Public domain |
| creak.wav | [Creaky wooden casket.ogg](https://commons.wikimedia.org/wiki/File:Creaky_wooden_casket.ogg) | stephan | Public domain |

## Voices

The sailors' shouts and the words of Jesus are spoken by the Kokoro speech model
(https://huggingface.co/hexgrad/Kokoro-82M), which is free to use under the Apache 2.0
licence, and made by `tools/make_voices.py`.

| Who | Kokoro voice |
|---|---|
| Red | am_adam |
| Green | am_onyx |
| Yellow | am_puck |
| Purple | bm_george |
| Jesus | bm_george, spoken slowly |
