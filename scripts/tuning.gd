extends RefCounted
## THE ONE FILE WITH ALL TUNING VALUES.
## Every mass, size, rate, colour and camera number of the game lives here and
## nowhere else. Change a value here and the whole game follows.
## Units: metres, kilograms, seconds, degrees where the name says so.

# --- Nature -----------------------------------------------------------------
const GRAVITY := 9.81            # m/s^2, acceleration of gravity at the Earth's surface
const WATER_DENSITY := 1000.0    # kg/m^3, fresh water (the Sea of Galilee is a freshwater lake)
const WATER_LEVEL := 0.0         # height of the flat water surface in the world

# --- Ship hull (a plain rectangular box for now) ------------------------------
const HULL_LENGTH := 8.0         # m, bow to stern
const HULL_BEAM := 2.4           # m, side to side
const HULL_DEPTH := 1.2          # m, keel (bottom) to top edge of the sides
const HULL_MASS := 2000.0        # kg, empty ship without crew
const HULL_CELL_SIZE := 0.2      # m, edge of one buoyancy cell (smaller = more exact, slower)
const WATER_DAMPING_RATE := 2.0  # 1/s, how strongly the water brakes the hull's motion
const DECK_HEIGHT := 0.4         # m above the keel: the floor the sailors walk on
const HULL_WALL_THICKNESS := 0.1 # m, only for the looks of the grey-box model

# --- Sailors ------------------------------------------------------------------
const SAILOR_COUNT := 4
const SAILOR_MASS := 200.0       # kg each (from the build plan)
const SAILOR_HEIGHT := 1.6       # m, looks only
const SAILOR_RADIUS := 0.25      # m, looks only
const SAILOR_COM_HEIGHT := 0.9   # m above the feet: where a sailor's weight acts
const SAILOR_WALK_SPEED := 2.0   # m/s
const DECK_EDGE_MARGIN := 0.3    # m a sailor stays away from the hull sides and ends
const SAILOR_START_SPACING := 1.0  # m between sailors along the centreline at the start

# --- Controls -----------------------------------------------------------------
const STICK_DEADZONE := 0.25     # stick movement below this is ignored

# --- Looks (grey box) ---------------------------------------------------------
const HULL_COLOR := Color(0.55, 0.55, 0.55)
const DECK_COLOR := Color(0.7, 0.7, 0.7)
const WATER_COLOR := Color(0.15, 0.4, 0.7, 0.75)
const SKY_COLOR := Color(0.75, 0.85, 0.95)
const SAILOR_COLORS := [
	Color(0.9, 0.3, 0.3),   # sailor 1: red
	Color(0.3, 0.75, 0.35), # sailor 2: green
	Color(0.95, 0.8, 0.2),  # sailor 3: yellow
	Color(0.7, 0.4, 0.9),   # sailor 4: purple
]
const KEYBOARD_MARKER_COLOR := Color(1, 1, 1)
const WATER_PLANE_SIZE := 200.0  # m
const CAMERA_POSITION := Vector3(0.0, 5.0, 9.0)   # behind and above the stern
const CAMERA_LOOK_AT := Vector3(0.0, 0.3, 0.0)
const CAMERA_FOV := 50.0         # degrees
const SUN_ROTATION_DEGREES := Vector3(-50.0, -30.0, 0.0)
