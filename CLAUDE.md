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

- Tests: `./run_tests.sh` (exit code 0 means all passed; takes a bit over a minute).
- Game: `godot --path .` from the repository folder.

## Where things are

- `scripts/tuning.gd`: every tuning value.
- `scripts/physics_laws.gd`: every physics formula, each named after its law.
- `scripts/hull_shape.gd`: the shape of the hull (geometry only, no forces).
- `scripts/ship.gd`: the ship; adds up the forces and hands them to Godot.
- `scripts/sailor.gd`: one sailor walking on the deck.
- `scripts/leak.gd`: one leak (a hole in the hull) and its patching.
- `scripts/main.gd`: the game scene, controls and on-screen readout.
- `tests/run_tests.gd`: the headless tests.

## Conventions

- The bow points to -Z, starboard (right) is +X, up is +Y.
- Heel is positive when the starboard side goes down.
- The ship's own origin is the point where the empty hull's weight acts, not
  the middle of the hull. Use `hull_shape.gd` for keel and rim heights.
- A test script that fails to load never quits by itself. Run one-off Godot
  scripts with `timeout`.
- Scripts load each other with `preload`, not `class_name`, so the tests run
  on a fresh checkout without opening the editor first.
