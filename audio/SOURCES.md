# Where the sounds come from

Most sounds are made by `tools/make_audio.py` from arithmetic alone. These are cut from
recordings on Wikimedia Commons by `tools/fetch_recordings.py`. All are in the public
domain or CC0 and may be used freely, except where the licence says CC BY: that one
requires naming its maker, which this list does.

| Used for | Recording on Wikimedia Commons | By | Licence |
|---|---|---|---|
| rain.ogg | [Rain (1).ogg](https://commons.wikimedia.org/wiki/File:Rain_(1).ogg) | ezwa | Public domain |
| waves.ogg, wave_crash.wav | [Waves.ogg](https://commons.wikimedia.org/wiki/File:Waves.ogg) | Dsw4 | Public domain |
| wind.ogg | [Killiney Hill Storm Floris 20250804 1537.ogg](https://commons.wikimedia.org/wiki/File:Killiney_Hill_Storm_Floris_20250804_1537.ogg) | Karlunun | CC0 |
| thunder1.wav, thunder2.wav, thunder3.wav | [Storm thunderbolts.ogg](https://commons.wikimedia.org/wiki/File:Storm_thunderbolts.ogg) | stephan | Public domain |
| splash.wav, splash_big.wav | [Bathtub water splashes.ogg](https://commons.wikimedia.org/wiki/File:Bathtub_water_splashes.ogg) | gradha | Public domain |
| hammer.wav, patch_done.wav, thud.wav | [Knocking on wood or door.ogg](https://commons.wikimedia.org/wiki/File:Knocking_on_wood_or_door.ogg) | stephan | Public domain |
| leak.ogg | [Faucet water into sink.ogg](https://commons.wikimedia.org/wiki/File:Faucet_water_into_sink.ogg) | stephan | Public domain |
| rolling.ogg | [WWS Woodenbarrel.ogg](https://commons.wikimedia.org/wiki/File:WWS_Woodenbarrel.ogg) | Work With Sounds / La Fonderie | CC BY 4.0 |
| sinking.wav | [Water bubbles chortling.ogg](https://commons.wikimedia.org/wiki/File:Water_bubbles_chortling.ogg) | stephan | Public domain |
| creak.wav | [Creaky wooden casket.ogg](https://commons.wikimedia.org/wiki/File:Creaky_wooden_casket.ogg) | stephan | Public domain |

## Voices

The sailors' shouts and the words of Jesus are spoken by the Chatterbox speech model
(https://huggingface.co/ResembleAI/chatterbox, MIT licence), made by `tools/make_voices.py`.
Each sailor's voice comes from a short example clip in `tools/voice_refs/`. Those clips
were made with the Kokoro speech model (https://huggingface.co/hexgrad/Kokoro-82M,
Apache 2.0 licence), so no real person's voice is copied.
