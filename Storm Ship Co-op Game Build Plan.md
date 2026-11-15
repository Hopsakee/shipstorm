# Storm Ship Co-op Game: Build Plan

## The idea

A silly, cartoony local co-op game for four players on one computer, each with a game controller. The crew must keep a ship from sinking in an ever-worsening storm. Jesus sleeps in the stern. The game is a fun introduction to the Bible story of Jesus calming the storm.

## The message and how it lands

- Players first try to let Jesus sleep as long as possible, because that feels like the goal.
- Waking him is never punished and never a game over. It is the hopeful ending: the storm goes quiet and calm returns.
- The score is framed as how long the crew tried on their own, not as win or lose.
- After the first run the message lands. In later runs players will probably try to keep the ship afloat as long as possible, and that is fine.

## Core rules

- Four identical sailors. Everyone can do everything, no fixed jobs.
- Jesus sleeps in the stern. Any player can walk to him and hold a button for about two seconds to wake him.
- Because waking is a physical, visible act, one player can sneak off while the others bail, and the others can shout or body-block the stern.
- Keep it simple: no inventory, no upgrades, no complex scoring.

## The four tasks

1. Patch leaks. Leaks appear in the hull, and the player stands at one and holds a button to patch it.
2. Bail water. A sailor can bail anywhere, but only if there is water where they stand. Each scoop removes more water the deeper the water is at that spot, up to a full bucket.
3. Push the loose barrel. A barrel rolls around the deck and must be pushed back into place, or it makes the ship tilt and take on more water.
4. Steer. A wave direction is shown on screen and the ship's angle drifts away from it unless someone is at the wheel. Hold the wheel and tilt the stick to point the bow into the waves. Facing the waves well means less water comes in, and facing them badly means more.

Problems spawn faster and faster as the storm grows. Players will swap tasks constantly, which is where the chaos and fun come from.

## Ship physics

The rule: real laws of nature, scaled for fun, never invented. Sizes, masses and rates are tuning knobs. The formulas are not.

- Buoyancy (Archimedes): the hull is divided into small cells. Each submerged cell pushes up with the weight of the water it displaces. Floating, tilting and righting all emerge from this, with no separate stability formula.
- Crew weight: each sailor weighs 200 kg and pushes down where they stand. All four on the left side makes the ship heel to the left, and vice versa.
- Water inside the hull has mass and finds its own level, so it runs to the low side and makes the heel worse. This is the real free surface effect.
- Leaks (Torricelli): inflow depends on the size of the hole and how deep it sits below the waterline. A ship that lies deeper leaks faster.
- Waves: waves hitting the side roll the ship and slop water over the edge. Waves taken on the bow pitch the ship but bring in far less water. This is why steering matters.
- Sinking and capsizing: the ship sinks when its total weight (hull, crew and water) exceeds what the hull can displace, and it floods quickly once the deck edge dips under.

What this gives the players for free:

- Water pools on the low side, so bailers must go there, which tilts the ship further. Someone else has to stand on the high side as a counterweight.
- A heavy, low-lying ship leaks faster, so falling behind snowballs in a way players can see coming.

Tuning knobs that are allowed: sailor mass, ship size and mass, wave height, hole sizes, bucket size, and damping.

## Making the danger readable

The players must never be surprised by sinking. Early on the crew should cope easily, so nobody wants to wake Jesus. Then danger climbs in clear, visible steps.

- Water level: a visible waterline inside the ship plus a bar on screen. This is the main danger gauge.
- Ship tilt: the ship leans further as the water rises.
- Screen edges flash red when the ship is close to sinking.
- Music: the tempo speeds up as danger rises.
- Sailor shouts: the cartoon crew yell more and more.
- Jesus meter: his sleeping face gets more restless as things get worse.
- Aim for a clear point where players can feel they have roughly ten seconds left, so waking him is a conscious decision.

## Tech choice

- Engine: Godot 4, latest stable version. Free and open source under the MIT license, so no restrictions for private projects.
- Built in 3D with a fixed camera, aiming at the look of Tactical Breach Wizards: low-poly models, flat colours, clean stylised lighting.
- Target hardware is a laptop or desktop with a GPU, so there is room for a proper water shader, rain, fog, lightning and dynamic lighting.
- Godot projects are plain text files and can be run and tested from the command line, which suits code written by an AI agent.
- Four gamepads on one machine are supported out of the box.
- The ship is a physics body in Godot's built-in 3D physics, with the buoyancy, crew and water forces from the Ship physics section applied to it.
- Art: start with simple shapes or free CC0 model packs, and replace them with nicer models once the game is fun.

## Build order

1. Window with a ship and four sailors that move with four controllers.
2. The ship physics model: buoyancy, crew weight, tilt, and water inside the hull that runs to the low side, with a visible waterline and a bar.
3. Leaks: spawn them, patch them, and make them add water until patched.
4. Bailing: scoop water out wherever a sailor stands in water, more per scoop in deeper water.
5. Jesus in the stern with the hold-to-wake action and the calm-storm ending.
6. Storm intensity timer that spawns problems faster over time.
7. Warning layers: tilt, red flash, music tempo, crew shouts, Jesus meter.
8. The barrel.
9. Steering with wave direction and the water modifier.
10. Ending screens: the calm ending when he wakes, a gentle sinking ending, and the "how long did you try" time.

## Playtest questions

- Do players see the sinking coming?
- Does at least one first-time player try to wake him early, and does the table react?
- Is it fun enough that people replay after the message lands?

## Testing alone

The game is built by one person, so it must be testable without four players.

- Bot sailors: any seat without a controller is filled by a simple computer-controlled sailor that walks to the most urgent problem. Bots are built early, right after the sailors can move, and stay in the game so it is also playable with one to three people.
- Bot personalities: a few settings such as diligent, lazy and one who wants to wake Jesus early, to imitate a real table.
- Automated playtests: the cloud session runs hundreds of bot-only games without graphics and reports how long crews survive and how the water level develops. This checks balance and whether sinking builds up gradually.
- Solo debug tools: a button to switch which sailor you control, keyboard control alongside a gamepad, a speed control for the storm, and keys to spawn a leak or a wave on demand.
- Real four-player sessions happen only at milestones. They are the only way to judge fun, shouting and the wake-up twist.

## Platforms

- Linux is the main platform. Development and play happen on Linux first.
- Windows is a second export from the same Godot project, checked at milestones.
- Nothing in the game may depend on a Windows-only feature.
