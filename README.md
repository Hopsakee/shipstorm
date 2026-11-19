# shipstorm

A silly local co-op game for four players: keep the ship afloat in a storm
while Jesus sleeps in the stern. See `Storm Ship Co-op Game Build Plan.md`.

Needs Godot 4.7.2 stable (Linux).

- Start the game: `godot --path .` (or open the project in Godot and press F5)
- Run the tests: `./run_tests.sh`
- Let bots play whole games and report: `./run_playtests.sh 3`
- Make all sound files again: `python3 tools/make_audio.py`, then `python3 tools/fetch_recordings.py`,
  then `python3 tools/make_voices.py` (need numpy, ffmpeg, onnxruntime and internet access)

## Controls

| What | Gamepad | Keyboard |
|---|---|---|
| Walk | left stick or d-pad | arrow keys or WASD |
| Take in the sail at the mast, patch a leak (both faster with two), work the steering oar, tie down a jar, pull a shipmate out of the water | hold A | hold Space |
| Bail: the faster you hit it, the faster it goes | hit A | hit Space |
| Steer while holding the steering oar | stick left / right | left / right |
| Climb back in after going overboard | hit A | hit Space |
| Push a loose jar home | walk against it | walk against it |
| Wake Jesus (stand next to him) | hold Y for 2 seconds | hold Enter for 2 seconds |
| Start the game, play again after the ending | Start | Enter |
| Take over the next sailor | | Tab |
| Show or hide the controls | | H |
| Show the physics numbers | | F1 |

Gamepads 1-4 control sailors 1-4. Sailors without a player are played by bots.
Bots never steer when a real player is in the game: the steering oar is yours.

Test keys for trying things alone: L makes a leak, K sends a set of big
waves, O breaks a jar loose, B switches the bots on and off, + and -
make the storm build up faster or slower.
