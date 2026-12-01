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
const HULL_SHEER := 0.45           # m: how much higher the hull's edge is at bow and stern than in the middle
const HULL_ROUNDNESS := 6.0      # shape of the cross-section: 1 = V shape, 2 = round bowl, 6 = nearly a box
const HULL_MASS := 2000.0        # kg, empty ship without crew
const HULL_COM_HEIGHT := 0.3     # m above the keel: where the empty ship's weight acts (low = ballast in the bottom)
const HULL_SHELL_THICKNESS := 0.05  # m, thickness of the hull; the space inside it can hold water
const HULL_CELL := Vector3(0.1, 0.1, 0.5)  # m, size of one buoyancy cell: sideways, up, lengthways
const HULL_CELL_SAMPLES := 4     # how finely a cell on the curved hull edge is measured
const HULL_MODEL_SEGMENTS := 24  # looks only: number of flat strips that draw the round hull
const WATER_DAMPING_RATE := 0.7 # 1/s, how strongly the water brakes the hull's motion

# --- Water inside the hull ------------------------------------------------------

# --- Leaks ----------------------------------------------------------------------
const LEAK_HOLE_RADIUS := 0.07       # m, radius of the round hole (14 cm across)
const LEAK_DISCHARGE_COEFFICIENT := 0.6  # how much a sharp-edged hole pinches the jet (0.6 is the textbook value)
const LEAK_MAX_COUNT := 10           # no new leak appears while this many are open
const LEAK_PATCH_SECONDS := 2.0      # how long a sailor must hold the button to patch a leak
const LEAK_PATCH_REACH := 0.8        # m, how close a sailor must stand to a leak to patch it
const LEAK_POST_HEIGHT := 0.6        # m, looks only: the red post that marks a leak
const LEAK_POST_RADIUS := 0.07       # m, looks only

# --- Waves and water over the edge ----------------------------------------------
const WAVE_LENGTH := 12.0 # m, crest to crest
const WAVE_DIRECTION := Vector2(0.0, 1.0)  # the way the waves travel (x, z): from far away towards the camera
const RIM_FLOW_COEFFICIENT := 0.6    # how easily water pours over the hull's edge (0.6 is the textbook value)
const RIM_SAMPLE_SPACING := 0.5      # m, how finely the hull's edge is checked for water coming over
const SUNK_DEPTH := 0.3              # m the top of the hull must be under the sea before the ship counts as sunk

# --- Turning (yaw) and steering ---------------------------------------------------
const TURNING_FACTOR := 2.0 # how strongly a long hull is turned sideways to the waves (0.9 is realistic; higher is scaled up for fun)
const STEERING_FORCE := 2600.0 # N, how hard a sailor can push the steering oar at full stick
const START_HEADING_OFFSET_DEGREES := 4.0  # the ship starts this far off "bow into the waves", at most
const WHEEL_SPOT := Vector2(0.55, 2.2)      # where the sailor stands to work the steering oar (x to starboard, y towards the stern)
const HELM_HAND_HEIGHT := 0.85       # m above the helmsman's feet: the oar's handle (looks only)
const HELM_HAND_REACH := 0.26        # m from the helmsman towards the hull side: the oar's handle (looks only)
const HELM_HAND_APART := 0.16        # m between the helmsman's two hands on the handle (looks only)
const HELM_FORK_ASTERN := 0.1        # m: the fork the oar rests in is this far astern of the helmsman (looks only)
const WHEEL_REACH := 0.7             # m, how close a sailor must stand to hold the wheel
const WHEEL_LUNGE_REACH := 1.0       # m: a sailor who is slipping can lunge for the wheel from this far

# --- Storm: gets worse in clear steps -----------------------------------------------
const STORM_STEP_SECONDS := 15.0 # the storm goes up one level this often
const STORM_MAX_LEVEL := 12 
const WAVE_AMPLITUDE_START := 0.10 # m, half the wave height at storm level 1
const WAVE_AMPLITUDE_PER_LEVEL := 0.055 # m added per storm level
const LEAK_INTERVAL_START := 16.0 # s between new leaks at storm level 1; divided by the level later on
const FIRST_LEAK_SECONDS := 4.0 # the first leak comes this soon
const WAVE_CHANGE_PER_SECOND := 0.06 # m per second: how fast the waves grow to a new storm level's height
const CALM_SECONDS := 5.0            # how long the storm takes to go quiet after Jesus wakes
const SINK_END_SECONDS := 6.5        # how long the sinking (and the great fish) is shown before the ending text

# --- The sail and the wind ---------------------------------------------------------
const AIR_DENSITY := 1.2             # kg/m^3
const SAIL_AREA := 14.0 # m^2 of sail when it is fully out
const SAIL_WIDTH := 4.2              # m, how wide the sail is; its height follows from its area
const SAIL_BELLY := 0.5               # m, looks only: how far the sail bellies out in the middle
const SAIL_DRAG := 1.2               # how hard a loose sail catches the wind (drag coefficient of a flat sheet)
const SAIL_CENTER_HEIGHT := 2.6 # m above the foot of the mast: where the wind's push on the sail acts
const WIND_SPEED_START := 3.0        # m/s of wind at storm level 1
const WIND_SPEED_PER_LEVEL := 2.2    # m/s added per storm level
const SAIL_FURL_SECONDS := 9.0       # how long one sailor needs to take the whole sail in (two do it in half the time)
const SAIL_REACH := 1.1              # m, how close to the mast a sailor must stand to haul on the sail
const SAIL_LOOSE_LEVELS := [6, 10]   # at these storm levels the wind tears part of the sail loose again
const SAIL_LOOSE_AMOUNT := 0.6       # how much of the sail comes loose then (1 = all of it)
const HAUL_CREAK_EVERY_SECONDS := 2.2  # the rope creaks this often while a sailor hauls on the sail
const HAUL_CREAK_VOLUME := 0.35      # and this loud (1 = full)
const BOT_SAIL_FROM := 0.05          # a bot goes to take in the sail when more than this much of it is out

# --- Wind shifts and big waves: what keeps the sailor at the wheel busy ---------------
const WIND_SHIFT_EVERY_LEVELS := 2   # the wind (and with it the waves) changes direction every so many storm levels
const WIND_SHIFT_MIN_DEGREES := 25.0 # smallest change of direction
const WIND_SHIFT_MAX_DEGREES := 45.0 # largest change of direction
const WIND_TURN_DEGREES_PER_SECOND := 8.0  # how fast the waves swing round to the new direction
const BIG_WAVE_FROM_LEVEL := 3       # sets of big waves start at this storm level
const BIG_WAVE_EVERY_SECONDS := 22.0 # time between sets of big waves
const BIG_WAVE_WARNING_SECONDS := 3.0  # "Big waves coming!" appears this long before they arrive
const BIG_WAVE_EXTRA := 0.15 # m added to the wave amplitude during a set
const BIG_WAVE_SECONDS := 6.0        # how long a set lasts
const BIG_WAVE_RISE_PER_SECOND := 0.15  # m per second: how fast a set of big waves builds and fades

# --- Slipping on a leaning deck -----------------------------------------------------
const DECK_GRIP := 0.35              # friction between feet and wet deck: a sailor slips when the deck leans more than about 19 degrees
const SLIDE_STOP_SPEED := 0.05       # m/s below which a sliding sailor counts as standing again

# --- Going overboard -----------------------------------------------------------------
const OVERBOARD_SPEED := 2.3         # m/s: a sailor who slides into the hull side faster than this goes over it
const OVERBOARD_SECONDS := 7.0       # how long it takes to climb back in alone
const RESCUE_SPEEDUP := 4.0          # a shipmate pulling makes climbing back this many times faster
const RESCUE_REACH := 1.1            # m, how close along the edge the shipmate must stand
const CLIMB_TAP_SECONDS := 0.25      # each press of the button by the swimmer takes this much off the climb

# --- Bailing ------------------------------------------------------------------------
const BUCKET_VOLUME := 0.008 # m^3, a full bucket (8 litres)
const BUCKET_OPENING_AREA := 0.04 # m^2: in shallow water a scoop takes this area times the water depth
const BAIL_SCOOP_SECONDS := 1.0      # one scoop per this many seconds while holding the button
const BAIL_TAP_SECONDS := 0.08 # tapping the button scoops faster: at most one scoop per this many seconds

# --- The loose barrel -----------------------------------------------------------------
const BARREL_MASS := 100.0 # kg
const BARREL_RADIUS := 0.3           # m
const BARREL_HOMES := [Vector2(-0.55, -2.6), Vector2(0.55, -2.6), Vector2(0.0, -1.85)]  # where the barrels belong (x to starboard, y towards the stern)
const BARREL_START_ROPES := [0.45, 1.0, 0.7]   # how tight each barrel's rope is at the start (1 = tight)
const ROPE_WEAR_SECONDS := 45.0      # a freshly tied rope works loose in this many seconds of storm
const ROPE_TIGHTEN_SECONDS := 2.0    # how long a sailor must hold the button to pull a slack rope tight
const ROPE_AFTER_PUSH := 0.2         # how tight the rope is when a barrel has just been pushed back home
const BARREL_TIE_REACH := 1.0        # m, how close a sailor must stand to tie a barrel down (enough for one who has just carried it home)
const BOT_TIE_BELOW := 0.3           # a bot goes to tie a barrel down when its rope is slacker than this
const MAST_RADIUS := 0.12            # m: the mast is solid, sailors and barrels cannot pass through it
const BARREL_HOME_RADIUS := 0.35     # m: pushed this close to home, it is chocked in place again
const BARREL_ROLLING_RESISTANCE := 0.03   # rolling friction as a fraction of its weight
const BARREL_BOUNCE := 0.3           # how much speed it keeps when it hits the hull side
const BARREL_PUSH_FORCE := 500.0     # N, how hard a sailor pushes it
const BARREL_TOUCH_MARGIN := 0.1      # m of slack when deciding whether a sailor touches the barrel
const BARREL_KNOCK_SPEED := 1.0       # m/s: a loose barrel rolling faster than this knocks over a sailor it hits
const KNOCKED_SECONDS := 1.0         # how long a knocked-over sailor cannot do anything
const BARREL_KICK_SPEED := 1.0       # m/s it gets when it breaks loose
const HOME_RING_COLOR := Color(1.0, 0.85, 0.3)   # the ring on the floor that shows where a loose jar belongs
const HOME_RING_SIZE := 1.15         # the home ring's size, in jar radii (inner edge)
const HOME_RING_WIDTH := 0.4         # how wide the home ring is, in jar radii

# --- Jesus -----------------------------------------------------------------------------
const JESUS_MASS := 80.0             # kg
const JESUS_SPOT := Vector2(0.0, 2.95)    # asleep in the stern
const JESUS_REACH := 0.9             # m, how close a sailor must stand to wake him
const JESUS_WAKE_SECONDS := 2.0      # how long the wake button must be held

# --- Danger warnings ---------------------------------------------------------------------
const EDGE_SAFE_MARGIN := 0.45       # m: with the hull's edge this far above the waves there is no edge danger
const EDGE_LOST_MARGIN := -0.2       # m: with the edge this far under the waves the edge danger is at its highest
const EDGE_MEMORY_SECONDS := 4.0     # the closest the edge came to the water in this many seconds counts
const DANGER_FLASH_FROM := 0.87      # screen edges flash red from this danger level (0 = dry, 1 = sinks)
const DANGER_SHOUT_FROM := 0.25      # the crew starts shouting from this danger level
const SHOUT_EVERY_SECONDS_LOW := 4.0  # s between shouts when the danger has just started
const SHOUT_EVERY_SECONDS_HIGH := 0.7 # s between shouts just before sinking
const SHOUT_PANIC_FROM := 0.6        # from this danger level the shouts turn to panic
const SHOUT_SECONDS := 1.5           # how long a shout stays visible
const MUSIC_VOLUME := 0.7           # how loud the soundtrack is next to the other sounds
const VOICE_VOLUME := 0.9
const MUSIC_HIGH_FROM := 0.3         # the driving layer of the soundtrack starts to come in at this tension
const MUSIC_HIGH_FULL := 0.85        # and is at full strength at this tension
const JESUS_RESTLESS_DEGREES := 14.0 # how far he tosses in his sleep at full danger

# --- Computer-controlled sailors ------------------------------------------------------------
const BOT_LAZY_REACTION_SECONDS := 4.0    # a lazy bot waits this long before picking up a job
const BOT_LAZY_SPEED := 0.6          # and walks at this fraction of full speed
const BOT_WAKER_DANGER := 0.3        # the "wake him early" bot goes for Jesus at this danger level
const BOT_STEER_FROM_DEGREES := 10.0 # a bot takes the wheel when the bow is this far off the waves
const BOT_STEER_UNTIL_DEGREES := 3.0 # and lets go of the wheel when the bow is this close to the waves again
const BOT_STEER_GAIN := 3.0          # how hard a bot pushes the wheel per radian the bow is off
const BOT_STEER_EASING := 2.0        # how much a bot eases off while the ship is already swinging round
const BOT_BAIL_SCOOPS_PER_SECOND := 2.0   # a bot bails at this steady pace (a lazy bot at half of it)
const BOT_CALL_STEER_SECONDS := 20.0 # a bot calls for someone to steer at most this often while the ship is off course
const BOT_BAIL_FROM_DEPTH := 0.03    # m of water at the deepest spot before a bot starts bailing

# --- Sailors ------------------------------------------------------------------
const SAILOR_COUNT := 4          # the most sailors the boat takes; the players choose 1 to 4 on the start screen
const SMALL_CREW_FEWER_LEAKS := true  # game rule: a crew of two gets half the leaks of a crew of four, and so on
const SAILOR_MASS := 200.0       # kg each (from the build plan)
const SAILOR_HEIGHT := 1.6       # m, looks only
const SAILOR_RADIUS := 0.25      # m, looks only
const SAILOR_COM_HEIGHT := 0.9   # m above the feet: where a sailor's weight acts
const SAILOR_WALK_SPEED := 2.0   # m/s
const SAILOR_BODY_RADIUS := 0.3   # m: sailors cannot stand closer together than twice this
const DECK_EDGE_MARGIN := 0.4    # m a sailor stays away from the hull sides and ends
const SAILOR_START_SPACING := 1.0  # m between sailors along the centreline at the start

# --- Controls -----------------------------------------------------------------
const STICK_DEADZONE := 0.25     # stick movement below this is ignored
const QUIT_HOLD_SECONDS := 1.5   # hold Esc (keyboard) or Back (controller) this long to close the game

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
const WOOD_COLOR := Color(0.5, 0.33, 0.2) # the hull's planks
const WOOD_LIGHT_COLOR := Color(0.58, 0.4, 0.25) # every other plank, for a planked look
const WOOD_DARK_COLOR := Color(0.22, 0.14, 0.09) # ribs, edge trim, mast, barrel hoops
const SKIN_COLOR := Color(0.93, 0.74, 0.58)
const EYE_COLOR := Color(0.08, 0.08, 0.1)
const SAIL_COLOR := Color(0.66, 0.6, 0.47) 
const HAIR_COLOR := Color(0.3, 0.2, 0.12)
const CUSHION_COLOR := Color(0.7, 0.15, 0.2)
const LANTERN_COLOR := Color(1.0, 0.8, 0.4)
const LANTERN_LIGHT_ENERGY := 2.0
const LANTERN_LIGHT_RANGE := 7.0
const MAST_SPOT := Vector2(0.0, -0.6)   # where the mast stands (x to starboard, y towards the stern); looks only
const MAST_HEIGHT := 5.2 
const RIB_SPACING := 0.7             # m between the ribs drawn across the hull bottom
const PROW_LENGTH := 1.0             # m, looks only: how far the pointed bow and stern reach beyond the hull
const STEM_POST_HEIGHT := 0.9        # m, looks only: the posts that rise at bow and stern
# Looks only: how the hull model is built. Read by tools/blender/hull.py, which makes
# assets/hull.glb. None of these change how the ship floats or what a sailor can do.
const HULL_LOOK_STRAKES := 7            # planks on each side, counted from the keel up to the edge
const HULL_LOOK_PLANK_LAP := 0.03       # m, how far the lower edge of each plank stands out over the plank below
const HULL_LOOK_STATIONS := 10          # flat pieces along the straight part of the hull
const HULL_LOOK_END_STATIONS := 6       # flat pieces along each curved end
const HULL_LOOK_END_RISE := 0.7         # m, how far the bottom sweeps up at the tip of bow and stern
const HULL_LOOK_END_FULLNESS := 0.6     # shape of the ends seen from above: 1 = round, lower = more pointed
const HULL_LOOK_END_FLARE := 0.6        # how much narrower the bottom gets than the edge towards the tips (0 = not at all)
const HULL_LOOK_RAIL_WIDTH := 0.16      # m, the rail lying on the hull's edge
const HULL_LOOK_RAIL_HEIGHT := 0.08     # m
const HULL_LOOK_WALE_SIZE := Vector2(0.05, 0.08)  # m, the thick band under the top plank: how far it stands out, how tall
const HULL_LOOK_RIB_WIDTH := 0.08       # m, a rib measured along the ship
const HULL_LOOK_RIB_THICKNESS := 0.05   # m, how far a rib stands out from the inside of the hull
const HULL_LOOK_KEEL_WIDTH := 0.12      # m, the keel timber under the bottom
const HULL_LOOK_KEEL_DEPTH := 0.08      # m
const HULL_LOOK_POST_WIDTH := 0.14      # m, the posts at bow and stern, measured across the ship
const HULL_LOOK_POST_DEPTH := 0.22      # m, the same posts measured along the ship
const HULL_LOOK_POST_LEAN := 0.25       # m, how far the top of each post leans outward
const HULL_LOOK_DECK_START := 0.45      # where each small deck begins, as a part of the curved end (0 = where the straight hull stops, 1 = the tip); further in and it hides the sleeper from the camera
const HULL_LOOK_DECK_DROP := 0.14       # m, the small decks at bow and stern lie this far below the edge
const HULL_LOOK_DECK_BEAM := 0.1        # m, the beam at the front of each small deck (square)
const HULL_LOOK_OUTLINE := 0.06         # m, thickness of the dark line drawn around the hull
const OUTLINE_COLOR := Color(0.05, 0.035, 0.03)  # the dark line around the hull and around everything in it: nearly black, a little warm
const OUTLINE_THICKNESS := 0.02         # m, thickness of the dark line around the figures and the things in the boat
const OUTLINE_MIN_SIZE := 0.08          # m: parts thinner than this (ropes, eyes) get no dark line, or they would turn into black blobs
const TUNIC_SASH_COLOR := Color(0.85, 0.75, 0.55)
const SANDAL_COLOR := Color(0.35, 0.22, 0.12)
const JESUS_SASH_COLOR := Color(0.6, 0.12, 0.15)
const NET_COLOR := Color(0.62, 0.55, 0.38)
const BASKET_COLOR := Color(0.72, 0.58, 0.34)
const FISH_COLOR := Color(0.75, 0.8, 0.85)
const ROPE_COLOR := Color(0.75, 0.66, 0.45)
const HILL_COLORS := [Color(0.55, 0.5, 0.33), Color(0.45, 0.48, 0.3), Color(0.6, 0.52, 0.38)]
const HILL_DISTANCE := 85.0          # m, looks only: the hills around the lake
const SUN_COLOR := Color(1.0, 0.9, 0.75)             # warm evening light
const SEA_DEEP_COLOR := Color(0.02, 0.16, 0.36) # wave troughs on a fair day
const SEA_CREST_COLOR := Color(0.06, 0.4, 0.55) # wave crests on a fair day
const SEA_STORM_DEEP_COLOR := Color(0.03, 0.08, 0.14)
const SEA_STORM_CREST_COLOR := Color(0.16, 0.3, 0.38)
const FOAM_COLOR := Color(0.92, 0.96, 1.0)
const SKY_TOP_COLOR := Color(0.2, 0.36, 0.66) 
const SKY_HORIZON_COLOR := Color(0.98, 0.78, 0.55) 
const SKY_STORM_TOP_COLOR := Color(0.05, 0.06, 0.1)
const SKY_STORM_HORIZON_COLOR := Color(0.2, 0.22, 0.28)
const SPLASH_COLOR := Color(0.7, 0.88, 1.0)
const BARREL_COLOR := Color(0.72, 0.4, 0.26)   # terracotta
const ROPE_TIGHT_COLOR := Color(0.3, 0.8, 0.3)
const ROPE_SLACK_COLOR := Color(0.95, 0.2, 0.15)
const WHEEL_COLOR := Color(0.3, 0.2, 0.1)
const WHEEL_HELD_COLOR := Color(1.0, 0.8, 0.1)   # the wheel lights up while a sailor holds it
const WHEEL_TURN_DEGREES := 15.0     # looks only: how far the steering oar swings at full stick
const ACTIVITY_COLOR := Color(1.0, 1.0, 0.6)
const LABEL_FONT_SIZE := 72           # size of the texts that float above sailors' heads
const LABEL_OUTLINE_SIZE := 20        # their dark outline, so they stay readable on any background
const ACTIVITY_FLASH_SECONDS := 0.9  # how long "Bailed 12 litres" stays above a sailor's head
const JESUS_COLOR := Color(0.95, 0.95, 0.9)
const SKY_STORM_COLOR := Color(0.12, 0.13, 0.18)
const SEA_STORM_COLOR := Color(0.07, 0.15, 0.25, 0.85)
const SEA_MESH_CELLS := 160          # looks only: how finely the sea surface is drawn
const RAIN_FROM_LEVEL := 3 # rain starts at this storm level
const LIGHTNING_FROM_LEVEL := 6 # lightning starts at this storm level
const LIGHTNING_EVERY_SECONDS := 7.0
const LIGHTNING_FLASH_ENERGY := 3.0  # how bright a lightning flash lights the scene
const LEAK_JET_COLOR := Color(0.5, 0.75, 1.0)
const LEAK_JET_RADIUS := 0.05        # m, looks only: thickness of the water jet from a leak
const LEAK_COLOR := Color(0.9, 0.1, 0.1)
# The water lying in the bottom of the ship (looks only; how much there is and how it lies is physics).
const INNER_WATER_SHALLOW_COLOR := Color(0.3, 0.52, 0.55, 0.45)  # a few centimetres deep: clear, the planks show through
const INNER_WATER_DEEP_COLOR := Color(0.07, 0.24, 0.3, 0.92)    # deep water: dark green-blue and nearly solid
const INNER_WATER_FOAM_COLOR := Color(0.88, 0.92, 0.88, 0.8)    # the pale rim where the water runs out on the floor
const INNER_WATER_DEEP_AT := 0.25    # m: from this depth on the water has the deep colour
const INNER_WATER_FOAM_DEPTH := 0.015# m: water shallower than this shows foam, and its ripples die down
const INNER_WATER_GRID := Vector2(0.1, 0.25)  # m between the points the surface is drawn with (across, along)
const INNER_WATER_ROUGHNESS := 0.08  # low: the water is shiny and catches the light
const INNER_WATER_RIPPLE_CALM := 0.004   # m: height of the ripples on a calm day
const INNER_WATER_RIPPLE_STORM := 0.02   # m: and in a full storm
const INNER_WATER_RIPPLE_FULL_AT := 0.6  # m of wave amplitude outside at which the ripples inside are at their highest
const INNER_WATER_RIPPLES := [[0.9, 1.0, 0.3], [0.55, -0.6, 1.0], [1.4, 0.2, -1.0]]  # trains of ripples: [wavelength in m, direction across, direction along]
const PANEL_COLOR := Color(0.05, 0.08, 0.14, 0.72)   # dark see-through panels behind the on-screen texts
const TEXT_COLOR := Color(0.96, 0.96, 0.92)
const ACCENT_COLOR := Color(1.0, 0.78, 0.25)         # titles and highlights
const BAR_DANGER_COLOR := Color(0.9, 0.2, 0.15)      # the water bar turns to this colour as the ship fills
const STORM_BAR_COLOR := Color(0.95, 0.6, 0.15)
const HELP_SECONDS := 15.0           # the controls stay on screen this long after the start (H shows them again)
const BAR_SIZE := Vector2(420.0, 28.0)        # pixels, the water bar on screen
const BAR_COLOR := Color(0.15, 0.4, 0.9)
const BAR_BACK_COLOR := Color(1.0, 1.0, 1.0, 0.6)
const WATER_PLANE_SIZE := 200.0  # m
const CAMERA_POSITION := Vector3(0.0, 11.0, 7.5)   # behind and above the stern
const CAMERA_LOOK_AT := Vector3(0.0, 0.0, 0.4)
const CAMERA_START_POSITION := Vector3(0.0, 3.2, 14.0)  # the low view from astern on the start screen and after the calm
const CAMERA_START_LOOK_AT := Vector3(0.0, 1.6, 0.0)
const CAMERA_GLIDE_SECONDS := 2.5    # how long the camera takes to move between its two views
const SPRAY_FROM_MARGIN := 0.3       # m: spray flies when the hull's edge is this close to the waves
const FOG_FAIR := 0.003              # how hazy the air is on a fair evening
const FOG_STORM := 0.012             # and in the full storm
const CAMERA_FOV := 50.0         # degrees
const SUN_ROTATION_DEGREES := Vector3(-50.0, -30.0, 0.0)

# --- The great fish that comes when the ship goes down (looks only) ------------------------------
const GREAT_FISH_SIZE := 18.0        # m: its head is about a third of this long, the whole fish a little longer
const GREAT_FISH_COLOR := Color(0.27, 0.38, 0.5)
const GREAT_FISH_BELLY_COLOR := Color(0.78, 0.82, 0.8)
const GREAT_FISH_MOUTH_COLOR := Color(0.55, 0.13, 0.16)
const GREAT_FISH_RISE_SECONDS := 2.4   # coming up from the deep ahead of the bow, mouth opening
const GREAT_FISH_GULP_SECONDS := 1.8   # gliding over the sinking ship and closing its mouth around it
const GREAT_FISH_DIVE_SECONDS := 2.3   # going back down
const GREAT_FISH_FLOAT_HEIGHT := 1.0   # m above the water: where the corner of its mouth is while it is at the surface
const GREAT_FISH_START_DEPTH := 7.0    # m under the surface where it starts
const GREAT_FISH_START_BACK := 7.0     # m further ahead of the bow where it starts
const GREAT_FISH_DIVE_DEPTH := 10.0    # m under the surface where it ends
const GREAT_FISH_DIVE_ON := 8.0        # m it swims on while diving
const GREAT_FISH_JAW_DEGREES := 38.0   # how wide the upper jaw opens (the lower jaw opens half as far)
const GREAT_FISH_NOSE_UP_DEGREES := 25.0    # how steeply it comes up
const GREAT_FISH_NOSE_DOWN_DEGREES := 30.0  # and goes down
const CAMERA_SINK_POSITION := Vector3(0.0, 15.0, 15.0)  # the camera pulls back when the ship goes down, to show the great fish
const CAMERA_SINK_LOOK_AT := Vector3(0.0, 0.0, -3.0)

# --- Texts on screen ---------------------------------------------------------------------------
const TEXT_CALM_TITLE := "\"Peace! Be still!\""
const TEXT_CALM_BODY := "The wind dropped and the sea went completely calm.\nYou tried on your own for %s."
const TEXT_SUNK_TITLE := "The ship went down..."
const TEXT_SUNK_BODY := "You tried on your own for %s.\nThere was someone asleep in the stern. He is never angry to be woken."
const TEXT_PLAY_AGAIN := "Press Enter or Start to play again\nHold Esc or Back to close the game"
# What appears above a sailor's head while they work.
const TEXT_WIND_SHIFT := "The wind shifts!"
const TEXT_SAIL_START := "The storm is here. Take in the sail!"
const TEXT_SAIL_LOOSE := "The sail has torn loose!"
const TEXT_SAIL_HAULING := "Taking in the sail %d%%"
const TEXT_HINT_SAIL := "Hold Space / A to take in the sail"
const TEXT_BIG_WAVE := "Big waves coming!"
const TEXT_SAIL_SHOUT := "The sail!"
const TEXT_KNOCKED := "Ouch!"
const TEXT_SLIPPING := "Whoa!"
const TEXT_TYING := "Tying it down %d%%"
const TEXT_HINT_TIE := "Hold Space / A to tie it down"
const TEXT_HINT_GRAB := "Hold Space / A to catch the jar"
const TEXT_CARRYING := "Take it to the yellow ring"
const TEXT_QUITTING := "Closing the game... %d%%"
const TEXT_OVERBOARD := "Help! Man overboard!"
const TEXT_CLIMBING := "Climbing back %d%%"
const TEXT_RESCUING := "Pulling %s in!"
const TEXT_PATCHING := "Patching %d%%"
const TEXT_PATCHING_TOGETHER := "Patching together %d%%"
const TEXT_BAILING_RATE := "Bailing %.0f L/s"
const TEXT_CALL_STEER := "Somebody steer!"
# The start screen. A word in [brackets] is drawn as a key cap (a key or a controller button).
const TEXT_START_TITLE := "Storm on the Sea of Galilee"
const TEXT_START_BODY := "Keep the boat afloat. Someone is asleep in the stern."
const TEXT_START_CREW_HEADER := "WHO IS IN THE BOAT"
const TEXT_START_CONTROLS_HEADER := "HOW TO PLAY"
const TEXT_KEYBOARD := "Keyboard"
const TEXT_CONTROLLER := "Controller"
const TEXT_CREW_SIZE := "Disciples in the boat: %d"
const TEXT_CREW_SIZE_KEYS := "[1] [2] [3] [4]"
const TEXT_CREW_SIZE_BUTTONS := "[LB] fewer  [RB] more"
const TEXT_CREW_BOTS := "Played by the computer: %d"
const TEXT_CREW_BOTS_KEYS := "[B] change"
const TEXT_CREW_BOTS_BUTTONS := "[X] change"
const TEXT_ROLE_PLAYER := "Player"
const TEXT_ROLE_COMPUTER := "Computer"
const TEXT_ROLE_EMPTY := "not aboard"
const TEXT_START_CONTROLS := [   # [what, keyboard, controller]
	["Walk", "[Arrows] or [WASD]", "[Left stick]"],
	["Patch, steer, take in the sail,\ncatch or tie a jar, pull in a mate", "Hold [Space]", "Hold [A]"],
	["Bail (tap fast!)", "Tap [Space]", "Tap [A]"],
	["Wake Jesus (stand next to him)", "Hold [Enter]", "Hold [Y]"],
	["Close the game", "Hold [Esc]", "Hold [Back]"],
]
const TEXT_START_PROMPT := "Press [Enter] or [Start] to begin"
const TEXT_START_TRY := "Until then you can walk around and try the buttons."
const TEXT_CREW_PLAYERS := "Players: %s"
const TEXT_CREW_BOT_NAMES := "Computer: %s"
const TEXT_CREW_NOBODY := "nobody"
const START_CARD_SIZE := Vector2(118, 64)   # pixels: one seat card on the start screen
const KEY_CAP_COLOR := Color(0.95, 0.93, 0.86)       # key caps on the start screen
const KEY_CAP_TEXT_COLOR := Color(0.1, 0.1, 0.12)
const EMPTY_SEAT_COLOR := Color(0.35, 0.35, 0.38, 0.6)
const SAILOR_NAMES := ["Red", "Green", "Yellow", "Purple"]
const AWARD_BAILER := "Bucket hero"
const AWARD_PATCHER := "Master plugger"
const AWARD_STEERER := "Helmsman"
const AWARD_TUMBLER := "Slippery feet"
const TEXT_STEERING := "Steering"
const TEXT_STEERING_LEFT := "<< Steering left"
const TEXT_STEERING_RIGHT := "Steering right >>"
const TEXT_BAILED := "Bailed %.0f litres"
const TEXT_NO_WATER := "No water here"
const TEXT_WAKING := "Waking him %d%%"
const TEXT_HINT_PATCH := "Hold Space / A to patch"
const TEXT_HINT_WHEEL := "Hold Space / A to steer"
const TEXT_HINT_WAKE := "Hold Enter / Y to wake him"
const SHOUTS_LOW := ["Bail!", "A leak!", "Hold on!", "Water!"]
const SHOUTS_HIGH := ["We're sinking!", "HELP!", "Wake him!", "We're going down!"]
