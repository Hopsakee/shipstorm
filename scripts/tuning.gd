extends RefCounted
## THE ONE FILE WITH ALL TUNING VALUES.
## Every mass, size, rate, colour and camera number of the game lives here and
## nowhere else. Change a value here and the whole game follows.
## Units: metres, kilograms, seconds, degrees where the name says so.

# --- Nature -----------------------------------------------------------------
const GRAVITY := 9.81            # m/s^2, acceleration of gravity at the Earth's surface
const WATER_DENSITY := 1000.0    # kg/m^3, fresh water (the Sea of Galilee is a freshwater lake)
const WATER_LEVEL := 0.0         # height of the flat water surface in the world

# --- Ship hull (a rounded boat cross-section, the same from bow to stern) ------
const HULL_LENGTH := 7.0         # m, bow to stern
const HULL_BEAM := 2.6           # m, side to side at the top edge
const HULL_DEPTH := 1.0          # m, keel (lowest point) to top edge of the sides
const HULL_ROUNDNESS := 6.0      # shape of the cross-section: 1 = V shape, 2 = round bowl, 6 = nearly a box
const HULL_MASS := 2000.0        # kg, empty ship without crew
const HULL_COM_HEIGHT := 0.3     # m above the keel: where the empty ship's weight acts (low = ballast in the bottom)
const HULL_SHELL_THICKNESS := 0.05  # m, thickness of the hull; the space inside it can hold water
const HULL_CELL := Vector3(0.1, 0.1, 0.5)  # m, size of one buoyancy cell: sideways, up, lengthways
const HULL_CELL_SAMPLES := 4     # how finely a cell on the curved hull edge is measured
const HULL_MODEL_SEGMENTS := 24  # looks only: number of flat strips that draw the round hull
const WATER_DAMPING_RATE := 2.0  # 1/s, how strongly the water brakes the hull's motion

# --- Water inside the hull ------------------------------------------------------
const TEST_KEY_WATER_RATE := 0.3     # m^3 per second scooped out with the temporary test key

# --- Leaks ----------------------------------------------------------------------
const LEAK_HOLE_RADIUS := 0.05       # m, radius of the round hole (10 cm across)
const LEAK_DISCHARGE_COEFFICIENT := 0.6  # how much a sharp-edged hole pinches the jet (0.6 is the textbook value)
const LEAK_SPAWN_SECONDS := 20.0     # a new leak appears this often (the storm timer will speed this up later)
const LEAK_MAX_COUNT := 6            # no new leak appears while this many are open
const LEAK_PATCH_SECONDS := 2.0      # how long a sailor must hold the button to patch a leak
const LEAK_PATCH_REACH := 0.8        # m, how close a sailor must stand to a leak to patch it
const LEAK_POST_HEIGHT := 0.6        # m, looks only: the red post that marks a leak
const LEAK_POST_RADIUS := 0.07       # m, looks only

# --- Sailors ------------------------------------------------------------------
const SAILOR_COUNT := 4
const SAILOR_MASS := 200.0       # kg each (from the build plan)
const SAILOR_HEIGHT := 1.6       # m, looks only
const SAILOR_RADIUS := 0.25      # m, looks only
const SAILOR_COM_HEIGHT := 0.9   # m above the feet: where a sailor's weight acts
const SAILOR_WALK_SPEED := 2.0   # m/s
const DECK_EDGE_MARGIN := 0.4    # m a sailor stays away from the hull sides and ends
const SAILOR_START_SPACING := 1.0  # m between sailors along the centreline at the start

# --- Controls -----------------------------------------------------------------
const STICK_DEADZONE := 0.25     # stick movement below this is ignored

# --- Looks (grey box) ---------------------------------------------------------
const HULL_COLOR := Color(0.55, 0.55, 0.55)
const WATER_COLOR := Color(0.15, 0.4, 0.7, 0.75)
const SKY_COLOR := Color(0.75, 0.85, 0.95)
const SAILOR_COLORS := [
	Color(0.9, 0.3, 0.3),   # sailor 1: red
	Color(0.3, 0.75, 0.35), # sailor 2: green
	Color(0.95, 0.8, 0.2),  # sailor 3: yellow
	Color(0.7, 0.4, 0.9),   # sailor 4: purple
]
const KEYBOARD_MARKER_COLOR := Color(1, 1, 1)
const LEAK_COLOR := Color(0.9, 0.1, 0.1)
const INNER_WATER_COLOR := Color(0.1, 0.3, 0.75)
const BAR_SIZE := Vector2(360.0, 26.0)        # pixels, the water bar on screen
const BAR_COLOR := Color(0.15, 0.4, 0.9)
const BAR_BACK_COLOR := Color(1.0, 1.0, 1.0, 0.6)
const WATER_PLANE_SIZE := 200.0  # m
const CAMERA_POSITION := Vector3(0.0, 5.0, 9.0)   # behind and above the stern
const CAMERA_LOOK_AT := Vector3(0.0, 0.3, 0.0)
const CAMERA_FOV := 50.0         # degrees
const SUN_ROTATION_DEGREES := Vector3(-50.0, -30.0, 0.0)
