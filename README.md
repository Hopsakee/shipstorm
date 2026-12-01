# shipstorm

A silly local co-op game for four players: keep the ship afloat in a storm
while Jesus sleeps in the stern. See `Storm Ship Co-op Game Build Plan.md`.

Needs Godot 4.7.2 stable (Linux).

- Start the game: `godot --path .` (or open the project in Godot and press F5)
- Run the tests: `./run_tests.sh`
- Let bots play whole games and report: `./run_playtests.sh 3`
- Make all sound files again: `python3 tools/make_audio.py`, then `python3 tools/fetch_recordings.py`,
  then `python3 tools/make_voices.py` (need numpy, ffmpeg, onnxruntime and internet access)

## Playing on other machines (no Godot needed)

`./export.sh` builds the game into stand-alone programs in the folder `build/`:
`shipstorm.x86_64` for Linux and the Steam Deck, `Shipstorm.exe` for Windows,
and a zip of each. Each is one file with the whole game, sounds included,
inside it. The script then starts the Linux build once without graphics to
check that every sound and the game itself were packed. Building needs Godot's
export templates, installed once on the building machine: in the editor,
*Editor > Manage Export Templates > Download and Install*.

- **Linux:** copy `Shipstorm-linux.zip` over, unzip it, double-click
  `shipstorm.x86_64` (or start it from a terminal). If it does not start, make
  it startable first: `chmod +x shipstorm.x86_64`.
- **Windows:** copy `Shipstorm-windows.zip` over, unzip it, double-click
  `Shipstorm.exe`. Windows warns about an unknown publisher the first time:
  click *More info*, then *Run anyway*.
- **Steam Deck:** switch to Desktop Mode, copy `Shipstorm-linux.zip` over
  (USB stick, or download it from your cloud drive) and unzip it. Then in
  Steam (still in Desktop Mode) choose *Games > Add a Non-Steam Game to My
  Library*, *Browse*, and pick `shipstorm.x86_64`. Back in Game Mode it is in
  your library under *Non-Steam*. Started this way, the Deck's own buttons
  work as gamepad 1 (Red); extra controllers connected by Bluetooth or USB
  become Green, Yellow and Purple.

The other machine needs reasonably modern graphics with up-to-date drivers
(Vulkan; most PCs from the last ten years, and the Steam Deck).

## Controls

| What | Gamepad | Keyboard |
|---|---|---|
| Walk | left stick or d-pad | arrow keys or WASD |
| Take in the sail at the mast, patch a leak (both faster with two), work the steering oar, catch a rolling jar, tie down a jar, pull a shipmate out of the water | hold A | hold Space |
| Bail: the faster you hit it, the faster it goes | hit A | hit Space |
| Steer while holding the steering oar | stick left / right | left / right |
| Climb back in after going overboard | hit A | hit Space |
| Push a loose jar home | walk against it | walk against it |
| Carry a loose jar home: catch it, walk it to the yellow ring, keep holding to tie it | hold A | hold Space |
| Wake Jesus (stand next to him) | hold Y for 2 seconds | hold Enter for 2 seconds |
| Start the game, play again after the ending | Start | Enter |
| Take over the next sailor | | Tab |
| Show or hide the controls | | H |
| Show the physics numbers | | F1 |
| Close the game | hold Back (Steam Deck: the View button) | hold Esc |

On the start screen you choose the crew: keys 1 to 4 (or LB / RB) set how
many disciples are in the boat, B (or X) sets how many of them the computer
plays. So you can play alone, with two to four people and no bots, or for
example with two people and two bots. The players get the first sailors (Red,
then Green...); gamepad 1 controls Red, gamepad 2 Green, and so on. The
keyboard starts on the first player's sailor that has no gamepad. A smaller
crew gets fewer leaks. When the ship goes down, a great fish comes for it.
Bots never steer when a real player is in the game: the steering oar is yours.

Test keys for trying things alone: L makes a leak, K sends a set of big
waves, O breaks a jar loose, B switches the bots on and off, + and -
make the storm build up faster or slower.
