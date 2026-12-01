# Shipstorm: standing rules

Read `Storm Ship Co-op Game Build Plan.md` first. It is the plan. If the plan
is unclear, or you want to deviate from it, stop and ask the owner.

## Rules

1. **Real physics only.** Physics uses real laws of nature, scaled for fun,
   never invented formulas. Every physics function names the law it
   implements in its comment. All physics formulas live in
   `scripts/physics_laws.gd`.
2. **One tuning file.** All tuning values (masses, sizes, rates, colours,
   camera numbers) live in `scripts/tuning.gd` and nowhere else. No such
   numbers in other scripts or in scene files. (Tolerances that only say how
   strict a test is may live in the test file.)
3. **Godot version is pinned to 4.7.2 stable.** Run `godot --version` at the
   start of a session and report the version you run. If it differs, tell the
   owner before doing anything else. Do not use features from newer versions.
4. **Linux is the main platform.** Nothing Windows-only. Windows is a second
   export, checked at milestones only.
5. **The owner does not read code.** Explain everything in plain language:
   in chat, in pull requests, and in the comments at the top of each file.
   Say what happens and what it means, not which functions changed.
6. **Every change comes with headless tests that you run yourself.** Run
   `./run_tests.sh` before every commit and show the numbers to the owner.
   Never skip or weaken a test to make it pass.
7. **Every pull request describes exactly how to check the result on a
   desktop:** the steps to get the branch, start the game, and what to look
   for. It also lists every assumption made, so the owner can decide on them.
8. **Build only the milestone that was asked for.** Nothing beyond it.

## How to run

- Tests: `./run_tests.sh` (exit code 0 means all passed; takes ten to fifteen minutes, so run it
  in the background and wait for it).
- Bot playtests: `./run_playtests.sh 3` lets bot crews play whole games without
  graphics and prints one line per game (how it ended, how long it took, how
  the water level developed). Use it to check balance after tuning changes.
- Game: `godot --path .` from the repository folder.
- Stand-alone builds: `./export.sh` makes `build/shipstorm.x86_64` (Linux and
  Steam Deck) and `build/Shipstorm.exe` (Windows), plus a zip of each, then
  checks the Linux build from the inside. Needs Godot's export templates for
  4.7.2 installed once. Before building it marks every sound file "keep as is"
  (`importer="keep"` in a generated, git-ignored `.import` note), because
  otherwise Godot packs converted copies and the built game is silent.

## Where things are

- `scripts/tuning.gd`: every tuning value and every text shown on screen.
- `scripts/physics_laws.gd`: every physics formula, each named after its law.
- `scripts/hull_shape.gd`: the shape of the hull (geometry only, no forces).
- `scripts/sea.gd`: the sea surface with its travelling wave.
- `scripts/ship.gd`: the ship; adds up the forces and hands them to Godot.
- `assets/hull.glb`: the look of the hull (planks, ribs, keel, posts, rail,
  end decks, the dark line around it, and the invisible lid that keeps the
  sea out of the inside). Made by `tools/blender/hull.py` from the sizes in
  `tuning.gd`; do not edit it by hand. After changing a `HULL_` value, run
  `blender -b --factory-startup --python tools/blender/hull.py` again. The
  game reads the file as it is when it starts, like the sound files.
- `scripts/sailor.gd`: one sailor walking in the ship.
- `scripts/leak.gd`: one leak (a hole in the hull) and its patching.
- `scripts/cargo.gd`, `scripts/barrel.gd`, `scripts/jesus.gd`: heavy things
  lying in the ship: the barrels (drawn as clay storage jars) on their ropes
  and the sleeping Jesus.
- `scripts/storm.gd`: game rules for how the storm grows in steps.
- `scripts/bot.gd`: computer-controlled sailors and their personalities.
- `scripts/models.gd`: looks only: builds the figures, barrel, wheel and mast
  out of simple shapes.
- `scripts/main.gd`: the game itself: rules, controls, weather, endings.
- `scripts/great_fish.gd`: the great fish that swallows the ship when it goes
  down (looks only; its shape is built in `models.gd`).
- `scripts/hud.gd`, `scripts/compass.gd`: everything drawn on top of the game.
- `scripts/sea_view.gd`: draws the sea with the same wave the physics uses.
- `scripts/inside_water_view.gd`: draws the water lying in the ship where the
  physics puts it (looks only), ending where it meets the curved floor.
- `scripts/audio.gd`: plays the soundtrack, weather, noises and voices.
- `audio/`: the sound files. Most are made by `tools/make_audio.py` from
  arithmetic alone. Rain, waves, wind, thunder, splashes, knocking and the
  creak are then replaced by pieces of public-domain recordings by
  `tools/fetch_recordings.py`; `audio/SOURCES.md` lists them. To rebuild, run
  the first script and then the second. Do not edit the files by hand.
- `tools/fetch_recordings.py`: downloads those recordings from Wikimedia
  Commons (slowly: the site refuses fast downloads) and cuts the pieces.
- `tools/make_audio.py`: makes the computed sound files. Needs numpy and ffmpeg.
- `tools/make_voices.py`: makes the sailors' spoken shouts with the Chatterbox
  speech model, which can act. The owner chose its emotion setting by ear
  (1.8, panicked). Every line a sailor can shout must be in its list; a test
  checks that none is missing. `tools/chatterbox_runner.py` drives the model
  and `tools/voice_refs/` holds one short example clip per sailor.
  Run the three tools in this order: make_audio, fetch_recordings, make_voices.
- `tools/screenshot.gd`: takes one picture of a fixed bot game, for comparing
  looks before and after a change (how to run it is at the top of the file).
- `tests/run_tests.gd`: the headless tests.
- `tests/playtest.gd`: one bot-only game for `run_playtests.sh`.
- `export_presets.cfg`: how Godot packs the Linux and Windows builds.
- `tools/check_export.gd`: looks inside a finished build (run by `export.sh`
  through the editor with `--main-pack`; finished builds cannot run scripts).

## Conventions

- The bow points to -Z, starboard (right) is +X, up is +Y.
- Heel is positive when the starboard side goes down.
- The ship's own origin is the point where the empty hull's weight acts, not
  the middle of the hull. Use `hull_shape.gd` for keel and rim heights.
- A test script that fails to load never quits by itself. Run one-off Godot
  scripts with `timeout`.
- Physics (forces, flows) lives in `ship.gd` and `physics_laws.gd`. Game rules
  (when leaks appear, what a button does, what a bot wants) are not physics
  and live in `main.gd`, `storm.gd` and `bot.gd`; say so in their comments.
- The setting is a fishing boat on the Sea of Galilee around 30 AD. Keep the
  looks to that time: no ship's wheel (a steering oar), no wooden casks (clay
  jars), tunics and head cloths, an oil lamp. In the code the steering oar
  still goes by the old name "wheel".
- Sound files are loaded straight from `audio/` when the game runs, not through
  Godot's importer, so the tests work on a fresh checkout. Nobody has
  listened to them in the cloud session: say so, and describe sounds by what
  was measured, not by how they "sound".
- The owner cannot be asked to judge sound from a description. For any new
  kind of sound, make two or three short samples, send them, and let the
  owner pick before putting one in the game.
- Bots must not repeat the same shout over and over: the owner found that
  annoying. A call is made when something happens, then only rarely.
- Special drawing effects (shaders) cannot be checked in the cloud session,
  which has no graphics card and only the simpler drawing mode. Prefer plain
  shapes and standard materials; the first sail used an effect and did not
  show on the owner's desktop.
- Computed noises sound mechanical to the owner ("like steam engines"); only
  real recordings were accepted for wind, water, rolling and the like. If no
  recording can be found for a noise, leave it out rather than compute it.
  (The computed music and drum were liked and stay.)
- Bots leave the steering and the sail to real players; for the sail a bot
  helps once a player has started hauling.
- The music must not speed up or rise in pitch with danger (the owner found
  that annoying). Danger is shown by blending in the driving layer.
- Balance is judged by the ladder in `./run_playtests.sh`: a crew that does
  nothing must sink clearly sooner than one that works but never steers, and
  that one clearly sooner than a crew that does everything.
- The inside water lies level from side to side only. Lengthways it follows
  the ship (ribs across the bottom stop it running along the hull).
- The crew is chosen on the start screen: 1 to 4 disciples, and how many of
  them are bots. Players get the first seats, bots the last. A smaller crew
  gets fewer leaks (`SMALL_CREW_FEWER_LEAKS`); playtest crews may have one to
  four letters, e.g. `CREW=d,d`.
- Scripts load each other with `preload`, not `class_name`, so the tests run
  on a fresh checkout without opening the editor first.
