# shipstorm

A silly local co-op game for four players: keep the ship afloat in a storm
while Jesus sleeps in the stern. See `Storm Ship Co-op Game Build Plan.md`.

Needs Godot 4.7.2 stable (Linux).

- Start the game: `godot --path .` (or open the project in Godot and press F5)
- Run the tests: `./run_tests.sh`
- Let bots play whole games and report: `./run_playtests.sh 3`

## Controls

| What | Gamepad | Keyboard |
|---|---|---|
| Walk | left stick or d-pad | arrow keys or WASD |
| Action: patch a leak, bail, hold the wheel | hold A | hold Space |
| Bail faster | tap A | tap Space |
| Steer while holding the wheel | stick left / right | left / right |
| Push the barrel | walk against it | walk against it |
| Wake Jesus (stand next to him) | hold Y for 2 seconds | hold Enter for 2 seconds |
| Play again after the ending | Start | Enter |
| Take over the next sailor | | Tab |
| Show the physics numbers | | F1 |

Gamepads 1-4 control sailors 1-4. Sailors without a player are played by bots.

Test keys for trying things alone: L makes a leak, K sends a set of big
waves, O breaks the barrel loose, B switches the bots on and off, + and -
make the storm build up faster or slower.
