extends Node3D
## The game. It builds the scene (sea, ship, crew, barrel, wheel, Jesus,
## camera, weather, display, sound) and runs the rules: the storm grows in
## steps, leaks appear, the barrel breaks loose, sailors (players or bots)
## walk, patch, bail, steer, push or catch the barrel and may wake Jesus. The game
## ends calm when Jesus is woken, or gently when the ship goes down (a great
## fish then comes up and swallows it, as in the story of Jonah).
## On the start screen the players choose how many disciples are in the boat
## (1 to 4) and how many of those the computer plays. The players get the
## first seats (Red, then Green...), the computer the last ones.
## Holding Esc (keyboard) or Back (controller) for a moment closes the game.
## All physics is in ship.gd and physics_laws.gd; this file is game rules.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Barrel = preload("res://scripts/barrel.gd")
const Jesus = preload("res://scripts/jesus.gd")
const Storm = preload("res://scripts/storm.gd")
const Bot = preload("res://scripts/bot.gd")
const Hud = preload("res://scripts/hud.gd")
const GameAudio = preload("res://scripts/audio.gd")
const SeaView = preload("res://scripts/sea_view.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const Models = preload("res://scripts/models.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const GreatFish = preload("res://scripts/great_fish.gd")

enum State { READY, PLAYING, CALMING, SINKING, ENDED }

# Settings a test or playtest may change before the game is added to the scene.
var all_bots := false          # true: every sailor is a bot, nobody plays
var bots_enabled := true       # false: seats without a player stand still
var personalities := [Bot.Personality.DILIGENT, Bot.Personality.DILIGENT,
	Bot.Personality.DILIGENT, Bot.Personality.DILIGENT]
var random_seed := 0           # 0 = different every time
var sound_enabled := true
var skip_intro := false        # true: no start screen, the storm begins at once
var idle_seats: Array = []     # playtests: these sailors count as players who do nothing at all
var scripted_controls := {}    # tests: seat number -> what that player's controller is doing
var allow_quit := true         # tests: false, so holding Esc only notes the wish to close
var quit_asked := false        # true once someone has held Esc or Back long enough
var crew_size: int = Tuning.SAILOR_COUNT   # how many disciples are in the boat (1 to 4)
var bot_count := -1            # how many of them the computer plays; -1 = every seat without a controller
## The crew chosen on the start screen, kept for "play again" (0 disciples = nothing chosen yet).
static var remembered_crew := 0
static var remembered_bots := 0

var ship: RigidBody3D
var barrel                     # the first barrel (kept for tests)
var barrels: Array = []        # all the barrels
var jesus
var great_fish                 # the great fish; only there once the ship has gone down
var hud
var audio
var state := State.PLAYING
var ended_by := ""             # "calm" or "sunk" once the game has ended
var play_seconds := 0.0        # how long the crew has tried on their own
var storm_seconds := 0.0       # the storm's clock (can be sped up with the test keys)
var storm_speed := 1.0
var storm_level := 1
var keyboard_sailor := 0
var leaks_spawned := 0
var flash_started_at := -1.0   # play time at which the red flash last came on (-1 = not on)
var danger_log: Array = []     # the danger level every 10 seconds, for playtest reports
var water_log: Array = []      # the water gauge every 10 seconds, for playtest reports
var _bots: Array = []
var _random := RandomNumberGenerator.new()
var _leak_clock := 0.0
var _state_clock := 0.0
var _big_wave_left := 0.0        # seconds the current set of big waves still lasts
var _big_wave_clock := 0.0       # seconds since the last set
var _big_wave_warned := false
var _base_amplitude := 0.0       # wave amplitude from the storm level alone
var _burst_amplitude := 0.0      # extra amplitude from a set of big waves
var _was_action: Array = []      # whether each sailor held the action button last step
var _quit_held := 0.0            # seconds Esc or Back has been held, to close the game
var _player_hauling := false     # was a player taking in the sail last step? Then a bot may come and help.
var _steer_call_clock := 1000.0   # seconds since a bot last called for someone to steer
var _shake := 0.0                # how hard the camera is shaking right now, in metres
var _follow: Node3D              # the sea, hills, rain and camera ride along with the ship
var _bolt: MeshInstance3D        # the lightning bolt
var _bolt_left := 0.0
var _spray: CPUParticles3D       # spray where the hull's edge nears the waves
var _night_sky: Node3D           # stars and moon after the calm
## What each sailor did this game, for the scores at the end.
var stats: Array = []
var _shout_clock := 0.0
var _lightning_clock := 0.0
var _details_shown := false
var _environment: Environment
var _sun: DirectionalLight3D
var _rain: CPUParticles3D
var _sea_view
var _wheel: Node3D
var _wheel_glow: MeshInstance3D
var _sky: ProceduralSkyMaterial
var _camera: Camera3D
var _camera_sink := 0.0          # 1 = the wider view of the sinking and the great fish
var _camera_high := 1.0          # 1 = the high playing view, 0 = the low view from astern
var _storm_look := 0.0           # how stormy the sky and sea look right now, 0..1
var _wheel_held := false


func _ready() -> void:
	if random_seed != 0:
		_random.seed = random_seed
	_build_world()
	if remembered_crew > 0 and not (all_bots or skip_intro):
		crew_size = remembered_crew
		bot_count = remembered_bots
	crew_size = clampi(crew_size, 1, Tuning.SAILOR_COUNT)
	if bot_count < 0:
		# Nothing chosen: one player per controller that is plugged in (at least one), bots for the rest.
		bot_count = crew_size - clampi(Input.get_connected_joypads().size(), 1, crew_size)
	bot_count = clampi(bot_count, 0, crew_size)
	ship = Ship.new()
	ship.set_crew(crew_size)
	ship.rotation.y = deg_to_rad(_random.randf_range(-1.0, 1.0) * Tuning.START_HEADING_OFFSET_DEGREES)
	if is_zero_approx(ship.rotation.y):
		ship.rotation.y = deg_to_rad(Tuning.START_HEADING_OFFSET_DEGREES)
	add_child(ship)
	for i in Tuning.BARREL_HOMES.size():
		var one := Barrel.new()
		one.setup(Tuning.BARREL_HOMES[i], Tuning.BARREL_START_ROPES[i])
		ship.add_cargo(one)
		barrels.append(one)
	barrel = barrels[0]
	jesus = Jesus.new()
	jesus.setup()
	ship.add_cargo(jesus)
	_build_wheel()
	hud = Hud.new()
	add_child(hud)
	hud.set_details_visible(false)
	if sound_enabled:
		audio = GameAudio.new()
		add_child(audio)
	# The boat sets out under sail. When the storm breaks, the sail has to come in.
	ship.sail_out = 1.0
	ship.wind_speed = Storm.wind_speed(1)
	_base_amplitude = Storm.wave_amplitude(1)
	ship.sea.amplitude = _base_amplitude
	_reset_crew_lists()
	if all_bots or skip_intro:
		state = State.PLAYING
	else:
		state = State.READY
		_camera_high = 0.0
		hud.show_start()
		hud.set_help_visible(false)
	_update_keyboard_marker()


## Fresh bots, button memory and scores for the crew that is in the ship now.
func _reset_crew_lists() -> void:
	_bots.clear()
	_was_action.clear()
	stats.clear()
	for i in ship.sailors.size():
		var bot := Bot.new()
		bot.personality = personalities[i]
		_bots.append(bot)
		_was_action.append(false)
		stats.append({"patched": 0, "bailed": 0.0, "steered": 0.0, "tumbles": 0})
	keyboard_sailor = _first_keyboard_seat()
	hud.show_crew(crew_size, player_count())


## How many of the disciples are played by people.
func player_count() -> int:
	return crew_size - bot_count


## The seat the keyboard starts on: the first player's seat that has no
## controller of its own, so a keyboard and a controller make two players.
func _first_keyboard_seat() -> int:
	var pads := Input.get_connected_joypads()
	for i in player_count():
		if not pads.has(i):
			return i
	return 0


## Game rule, start screen only: sets how many disciples are in the boat and
## how many of them the computer plays. At least one is always a player.
func choose_crew(disciples: int, bots: int) -> void:
	if state != State.READY:
		return
	crew_size = clampi(disciples, 1, Tuning.SAILOR_COUNT)
	bot_count = clampi(bots, 0, crew_size - 1)
	remembered_crew = crew_size
	remembered_bots = bot_count
	ship.set_crew(crew_size)
	_reset_crew_lists()
	_update_keyboard_marker()


func _physics_process(delta: float) -> void:
	ship.steer_input = 0.0
	match state:
		State.READY:
			# Before the storm: everyone can walk around and try the buttons.
			_crew_step(delta)
		State.PLAYING:
			_play_step(delta)
		State.CALMING:
			_state_clock += delta
			ship.sea.amplitude = move_toward(ship.sea.amplitude, 0.0,
				Storm.wave_amplitude(Tuning.STORM_MAX_LEVEL) / Tuning.CALM_SECONDS * delta)
			if _state_clock >= Tuning.CALM_SECONDS:
				_end(Tuning.TEXT_CALM_TITLE, Tuning.TEXT_CALM_BODY)
		State.SINKING:
			_state_clock += delta
			if _state_clock >= Tuning.SINK_END_SECONDS:
				_end(Tuning.TEXT_SUNK_TITLE, Tuning.TEXT_SUNK_BODY)
	# Once the great fish has closed its mouth around the ship, the ship is gone from sight.
	if great_fish != null and great_fish.has_swallowed():
		ship.visible = false


## One time step of the game while the crew is still trying on their own.
func _play_step(delta: float) -> void:
	play_seconds += delta
	# The controls leave the screen once the game is under way (H brings them back).
	if play_seconds >= Tuning.HELP_SECONDS and play_seconds - delta < Tuning.HELP_SECONDS:
		hud.set_help_visible(false)
	storm_seconds += delta * storm_speed
	if int(play_seconds / 10.0) >= danger_log.size():
		danger_log.append(ship.danger())
		water_log.append(ship.water_danger())

	# The storm grows in steps.
	var level := Storm.level_at(storm_seconds)
	if level != storm_level:
		storm_level = level
		if level % Tuning.WIND_SHIFT_EVERY_LEVELS == 0:
			# The wind shifts: the waves swing round and the ship must be turned to meet them.
			var turn := _random.randf_range(Tuning.WIND_SHIFT_MIN_DEGREES, Tuning.WIND_SHIFT_MAX_DEGREES)
			ship.sea.shift_wind(turn if _random.randf() < 0.5 else -turn)
			hud.show_banner("Storm level %d. %s" % [level, Tuning.TEXT_WIND_SHIFT])
		else:
			hud.show_banner("Storm level %d" % level)
		_sound("level_drum")
		if Tuning.SAIL_LOOSE_LEVELS.has(level) and ship.sail_out < Tuning.SAIL_LOOSE_AMOUNT:
			# A gust tears part of the sail loose again.
			ship.sail_out = Tuning.SAIL_LOOSE_AMOUNT
			hud.show_banner(Tuning.TEXT_SAIL_LOOSE)
			var lookout := _random.randi_range(0, ship.sailors.size() - 1)
			ship.sailors[lookout].shout(Tuning.TEXT_SAIL_SHOUT)
			_say(lookout, Tuning.TEXT_SAIL_SHOUT)
	ship.wind_speed = move_toward(ship.wind_speed, Storm.wind_speed(storm_level), delta)
	# Sets of big waves come at a steady pace, announced a few seconds ahead.
	if storm_level >= Tuning.BIG_WAVE_FROM_LEVEL:
		_big_wave_clock += delta * storm_speed
		if not _big_wave_warned and _big_wave_clock >= Tuning.BIG_WAVE_EVERY_SECONDS - Tuning.BIG_WAVE_WARNING_SECONDS:
			_big_wave_warned = true
			hud.show_banner(Tuning.TEXT_BIG_WAVE)
		if _big_wave_clock >= Tuning.BIG_WAVE_EVERY_SECONDS:
			start_big_waves()
	_big_wave_left = maxf(_big_wave_left - delta, 0.0)
	_base_amplitude = move_toward(_base_amplitude, Storm.wave_amplitude(storm_level),
		Tuning.WAVE_CHANGE_PER_SECOND * delta)
	_burst_amplitude = move_toward(_burst_amplitude,
		Tuning.BIG_WAVE_EXTRA if _big_wave_left > 0.0 else 0.0, Tuning.BIG_WAVE_RISE_PER_SECOND * delta)
	ship.sea.amplitude = _base_amplitude + _burst_amplitude

	# Leaks appear, faster at higher storm levels.
	_leak_clock += delta * storm_speed
	var wait: float = Tuning.FIRST_LEAK_SECONDS if leaks_spawned == 0 \
		else Storm.leak_interval(storm_level, crew_size)
	if _leak_clock >= wait:
		_leak_clock = 0.0
		if ship.leaks.size() < Tuning.LEAK_MAX_COUNT:
			spawn_leak()

	# The barrels' ropes work loose in the storm. A barrel whose rope has gone slack breaks free.
	for one in barrels:
		if one.wear_rope(delta * storm_speed):
			one.break_loose(Vector2.RIGHT.rotated(_random.randf_range(0.0, TAU)))

	_crew_step(delta)

	# Warnings follow the danger level.
	var danger: float = ship.danger()
	jesus.set_restless(danger)
	if Hud.flash_strength(danger) > 0.0:
		if flash_started_at < 0.0:
			flash_started_at = play_seconds
	else:
		flash_started_at = -1.0
	_shout_step(danger, delta)

	if ship.is_sunk():
		state = State.SINKING
		ended_by = "sunk"
		_state_clock = 0.0
		_sound("sinking")
		_sound("wave_crash", 0.8)
		# A great fish comes up from the deep, as for Jonah.
		great_fish = GreatFish.new()
		add_child(great_fish)
		great_fish.start(ship)


## Everything the sailors do in one time step.
func _crew_step(delta: float) -> void:
	var count: int = ship.sailors.size()
	var claims := {}
	var holding := []
	var pushes := []
	for barrel_i in barrels.size():
		pushes.append([])
	var waking := false
	var steered := false
	var hauling := 0   # how many sailors are taking in the sail this step
	var player_hauls := false
	var floor_pull: Vector3 = ship.floor_gravity()
	var idle := {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
	# A bot that is already on a job keeps it, so bots do not snatch jobs from each other.
	for i in count:
		if all_bots or (bots_enabled and not _is_player(i)):
			var held = _bots[i].held_job()
			if held != null and not claims.has(held) and (held is String or ship.leaks.has(held)
					or barrels.has(held) or ship.sailors.has(held)):
				claims[held] = i
	for i in count:
		var sailor = ship.sailors[i]
		sailor.helm = null
		var controls: Dictionary = idle
		if sailor.is_aboard() or _is_player(i):
			controls = _controls(i, claims, delta)
		var is_bot := not _is_player(i)
		var pressed_now: bool = controls["action"] and not _was_action[i]
		_was_action[i] = controls["action"]
		# A jar is held only while a player keeps the button down, aboard and on their feet.
		var carried = _barrel_held_by(sailor)
		if carried != null and (not controls["action"] or is_bot or not sailor.is_aboard()
				or sailor.knocked_left > 0.0):
			carried.let_go()
			carried = null
		if not sailor.is_aboard():
			# In the water beside the ship: all this sailor can do is climb back.
			holding.append(false)
			_overboard_step(i, pressed_now, delta)
			continue
		# A sailor who was knocked over by a barrel cannot do anything for a moment.
		sailor.knocked_left = maxf(sailor.knocked_left - delta, 0.0)
		if sailor.knocked_left > 0.0:
			controls = idle
			pressed_now = false
		var here: Vector2 = sailor.deck_position
		var near_leak := false
		var nearest_leak := INF
		for leak in ship.leaks:
			nearest_leak = minf(nearest_leak, here.distance_to(leak.deck_position))
			if here.distance_to(leak.deck_position) <= Tuning.LEAK_PATCH_REACH:
				near_leak = true
		# The steering oar. A sailor who is slipping can lunge for it from a bit
		# further away. With a leak in reach too, the button takes whichever is closer.
		var to_oar: float = here.distance_to(Tuning.WHEEL_SPOT)
		var oar_reach: float = Tuning.WHEEL_LUNGE_REACH if sailor.slide_velocity != Vector2.ZERO \
			else Tuning.WHEEL_REACH
		var at_wheel: bool = to_oar <= oar_reach
		var steering: bool = controls["action"] and at_wheel and to_oar < nearest_leak
		if steering and carried != null:
			carried.let_go()
			carried = null
		# What else can be done right here, in order of importance: pull a
		# shipmate out of the water, tie down a barrel whose rope is not tight.
		var swimmer = null
		for mate in ship.sailors:
			if not mate.is_aboard() and here.distance_to(mate.deck_position) <= Tuning.RESCUE_REACH:
				swimmer = mate
		var tie_barrel = null   # with several jars in reach, the slackest rope comes first
		for barrel_here in barrels:
			if barrel_here.in_reach(here) and barrel_here.rope < 1.0 \
					and (tie_barrel == null or barrel_here.rope < tie_barrel.rope):
				tie_barrel = barrel_here
		var at_mast: bool = ship.sail_out > 0.0 and state == State.PLAYING \
			and here.distance_to(Tuning.MAST_SPOT) <= Tuning.SAIL_REACH
		sailor.bail_clock = minf(sailor.bail_clock + delta, Tuning.BAIL_SCOOP_SECONDS)
		sailor.work_clock += delta
		var doing := ""
		var busy := false   # true when the action button is used for something other than bailing
		if steering:
			# Holding the steering oar: the stick steers instead of walking.
			busy = true
			if not steered:
				ship.steer_input = controls["steer"]
				steered = true
				stats[i]["steered"] += delta
			doing = Tuning.TEXT_STEERING
			if controls["steer"] < -0.2:
				doing = Tuning.TEXT_STEERING_LEFT
			elif controls["steer"] > 0.2:
				doing = Tuning.TEXT_STEERING_RIGHT
			# Holding the oar is also holding on: no slipping. The sailor steps
			# up to the oar's handle and takes it in both hands.
			sailor.slide_velocity = Vector2.ZERO
			sailor.place(sailor.deck_position.move_toward(Tuning.WHEEL_SPOT, Tuning.SAILOR_WALK_SPEED * delta))
			sailor.helm = _wheel_glow
		else:
			# A player holding the button next to a rolling jar catches it
			# instead of being bowled over, and carries it along.
			if carried == null and controls["action"] and not is_bot:
				for rolling in barrels:
					if rolling.loose and rolling.holder == null and rolling.touches(here):
						sailor.slide_velocity = rolling.catch_by(sailor, sailor.slide_velocity, Tuning.SAILOR_MASS)
						carried = rolling
						break
			var before: Vector2 = sailor.deck_position
			sailor.walk(controls["move"], delta)
			_slide_step(sailor, floor_pull, delta, carried.mass if carried != null else 0.0)
			if carried != null:
				busy = true
				doing = Tuning.TEXT_CARRYING
				if carried.carry(sailor.deck_position, (sailor.deck_position - before) / delta):
					doing = ""   # home again: keep holding to tie it down
			for barrel_i in barrels.size():
				var rolling = barrels[barrel_i]
				if carried != null or rolling.holder != null:
					continue
				if rolling.loose and rolling.touches(sailor.deck_position):
					if controls["move"].length() > 0.1:
						pushes[barrel_i].append(controls["move"].limit_length(1.0))
					elif rolling.velocity.length() > Tuning.BARREL_KNOCK_SPEED and sailor.knocked_left <= 0.0:
						# The rolling barrel bowls the sailor over and carries them along.
						sailor.knocked_left = Tuning.KNOCKED_SECONDS
						sailor.slide_velocity = rolling.velocity
						sailor.flash_activity(Tuning.TEXT_KNOCKED)
						stats[i]["tumbles"] += 1
						_say(i, Tuning.TEXT_KNOCKED)
						_sound("thud")
						_shake = 0.12
		if not sailor.is_aboard():
			holding.append(false)
			continue   # slid over the side just now
		holding.append(controls["action"] and near_leak and not steering and carried == null)
		if controls["action"] and near_leak and not steering and carried == null:
			busy = true
			var together := _patch_workers(here) > 0
			doing = (Tuning.TEXT_PATCHING_TOGETHER if together else Tuning.TEXT_PATCHING) \
				% roundi(_patch_progress(here, delta) * 100.0)
		elif controls["action"] and not busy and swimmer != null:
			# Pulling a shipmate back in.
			busy = true
			swimmer.overboard_left -= delta * (Tuning.RESCUE_SPEEDUP - 1.0)
			doing = Tuning.TEXT_RESCUING % Tuning.SAILOR_NAMES[ship.sailors.find(swimmer)]
		elif controls["action"] and not busy and at_mast:
			# Hauling the sail in. More hands make lighter work.
			busy = true
			hauling += 1
			if _is_player(i):
				player_hauls = true
			doing = Tuning.TEXT_SAIL_HAULING % roundi((1.0 - ship.sail_out) * 100.0)
			# No calling out while hauling (the owner found the shouted "Heave!" odd):
			# only the rope creaks now and then.
			if sailor.work_clock >= Tuning.HAUL_CREAK_EVERY_SECONDS:
				sailor.work_clock = 0.0
				_sound("creak", Tuning.HAUL_CREAK_VOLUME, 0.9 + 0.08 * i)
		elif controls["action"] and not busy and tie_barrel != null:
			busy = true
			tie_barrel.tighten(delta)
			doing = Tuning.TEXT_TYING % roundi(tie_barrel.rope * 100.0)
			if sailor.work_clock >= 0.6:
				sailor.work_clock = 0.0
				_sound("creak", 0.45)
		if controls["action"] and near_leak and not steering and carried == null and sailor.work_clock >= 0.4:
			sailor.work_clock = 0.0
			_sound("hammer", 0.7, 0.9 + 0.1 * i)
		# Bailing: every press of the button is a scoop, so the faster you hit it
		# the faster the water goes. Holding it down also works, but is the slowest.
		# A bot scoops at its own steady pace.
		if is_bot and controls["action"]:
			var pace: float = Tuning.BOT_BAIL_SCOOPS_PER_SECOND \
				* (0.5 if _bots[i].personality == Bot.Personality.LAZY else 1.0)
			pressed_now = sailor.bail_clock >= 1.0 / pace
		if controls["action"] and not busy and scoop_allowed(sailor.bail_clock, pressed_now):
			# One scoop with the bucket where the sailor stands.
			sailor.bail_clock = 0.0
			var scoop: float = ship.bail(sailor.deck_position)
			if scoop > 0.0:
				sailor.count_scoop(scoop)
				stats[i]["bailed"] += scoop * 1000.0
				_sound("splash", 0.55, 0.85 + minf(sailor.bail_rate() * 8.0, 0.5))
			else:
				sailor.flash_activity(Tuning.TEXT_NO_WATER)
		if doing == "" and sailor.bail_rate() > 0.0:
			doing = Tuning.TEXT_BAILING_RATE % (sailor.bail_rate() * 1000.0)
		var near_jesus: bool = here.distance_to(jesus.deck_position) <= Tuning.JESUS_REACH
		if controls["wake"] and near_jesus:
			waking = true
			doing = Tuning.TEXT_WAKING % roundi(clampf((jesus.wake_seconds + delta)
				/ Tuning.JESUS_WAKE_SECONDS, 0.0, 1.0) * 100.0)
		# A player who is not doing anything gets a hint about what can be done here.
		if doing == "" and _is_player(i):
			if near_leak:
				doing = Tuning.TEXT_HINT_PATCH
			elif at_wheel:
				doing = Tuning.TEXT_HINT_WHEEL
			elif at_mast:
				doing = Tuning.TEXT_HINT_SAIL
			elif _catchable_barrel(here) != null:
				doing = Tuning.TEXT_HINT_GRAB
			elif tie_barrel != null:
				doing = Tuning.TEXT_HINT_TIE
			elif near_jesus:
				doing = Tuning.TEXT_HINT_WAKE
		sailor.show_activity(doing)
	_keep_sailors_apart()
	_wheel_held = steered
	_player_hauling = player_hauls
	ship.furl_sail(hauling, delta)
	for workers in ship.patch_leaks(holding, delta):
		for worker in workers:
			stats[worker]["patched"] += 1
		_sound("patch_done")
	# With players in the game the bots leave the steering alone, but they do call for it.
	# (Once at the moment the ship goes off course, then only every so often: the
	# owner found the constant calling annoying.)
	if absf(rad_to_deg(ship.heading_error())) <= Tuning.BOT_STEER_FROM_DEGREES or steered:
		_steer_call_clock = Tuning.BOT_CALL_STEER_SECONDS   # back on course: the next time it goes wrong, call at once
	else:
		_steer_call_clock += delta
	if not all_bots and bots_enabled and not steered and ship.sea.amplitude > 0.0 \
			and absf(rad_to_deg(ship.heading_error())) > Tuning.BOT_STEER_FROM_DEGREES \
			and _steer_call_clock >= Tuning.BOT_CALL_STEER_SECONDS and state == State.PLAYING:
		_steer_call_clock = 0.0
		for i in count:
			if not _is_player(i) and ship.sailors[i].is_aboard():
				ship.sailors[i].shout(Tuning.TEXT_CALL_STEER)
				_say(i, Tuning.TEXT_CALL_STEER)
				break
	for barrel_i in barrels.size():
		barrels[barrel_i].step(delta, ship.global_transform.basis, pushes[barrel_i])
	if jesus.wake_step(waking, delta):
		wake_jesus()


## A sailor in the water beside the ship: floats along at the edge and
## climbs back in. Alone that takes a while; hitting the button helps, and a
## shipmate pulling from the edge helps a lot more.
func _overboard_step(index: int, pressed_now: bool, delta: float) -> void:
	var sailor = ship.sailors[index]
	sailor.overboard_left -= delta
	if pressed_now:
		sailor.overboard_left -= Tuning.CLIMB_TAP_SECONDS
	# Float beside the hull, head above the water.
	var beside := Vector3(sailor.overboard_side * (HullShape.half_beam() + 0.45), 0.0, sailor.deck_position.y)
	var world: Vector3 = ship.global_transform * beside
	world.y = ship.sea.height_at(world.x, world.z) - Tuning.SAILOR_HEIGHT * 0.7
	sailor.position = ship.global_transform.affine_inverse() * world
	sailor.show_activity(Tuning.TEXT_CLIMBING % roundi(clampf(1.0 - sailor.overboard_left
		/ Tuning.OVERBOARD_SECONDS, 0.0, 1.0) * 100.0))
	if sailor.overboard_left <= 0.0:
		sailor.overboard_left = 0.0
		sailor.place(sailor.deck_position)


## Holding Esc on the keyboard or Back (on a Steam Deck: the View button) on
## any controller for a moment closes the game. Holding, not pressing, so a
## knock against the button in the middle of a storm does not end it.
func _quit_step(delta: float) -> void:
	var held := Input.is_physical_key_pressed(KEY_ESCAPE)
	for pad in Input.get_connected_joypads():
		held = held or Input.is_joy_button_pressed(pad, JOY_BUTTON_BACK)
	_quit_held = _quit_held + delta if held else 0.0
	if held:
		hud.show_banner(Tuning.TEXT_QUITTING % roundi(minf(_quit_held / Tuning.QUIT_HOLD_SECONDS, 1.0) * 100.0))
	if _quit_held >= Tuning.QUIT_HOLD_SECONDS and not quit_asked:
		quit_asked = true
		if allow_quit:
			get_tree().quit()


## Game rule: may a sailor scoop now? Holding the button gives one scoop per
## BAIL_SCOOP_SECONDS; a fresh press of the button already after BAIL_TAP_SECONDS.
static func scoop_allowed(seconds_since_last_scoop: float, pressed_now: bool) -> bool:
	return seconds_since_last_scoop >= Tuning.BAIL_SCOOP_SECONDS \
		or (pressed_now and seconds_since_last_scoop >= Tuning.BAIL_TAP_SECONDS)


## Slipping: on a deck that leans too far for the feet to grip, a sailor
## slides downhill (Coulomb friction) until the lean eases or the hull side stops them.
## `carried_mass` is a jar the sailor holds: gravity pulls on it too, but only
## the sailor's feet grip, so a sailor with a jar slips sooner. (The jar's own
## rolling resistance is small and left out.)
func _slide_step(sailor, floor_pull: Vector3, delta: float, carried_mass := 0.0) -> void:
	var before: Vector2 = sailor.slide_velocity
	var grip: float = Laws.shared_grip(Tuning.DECK_GRIP, Tuning.SAILOR_MASS, carried_mass)
	var change: Vector2 = Laws.sliding_acceleration(Vector2(floor_pull.x, floor_pull.y), floor_pull.z,
		grip, before) * delta
	var after := before + change
	# Friction can stop a slide but never turns it round.
	if before.length() > 0.0 and after.dot(before) <= 0.0:
		after = Vector2.ZERO
	if before == Vector2.ZERO and after.length() > 0.0:
		sailor.flash_activity(Tuning.TEXT_SLIPPING)
		stats[ship.sailors.find(sailor)]["tumbles"] += 1
		_say(ship.sailors.find(sailor), Tuning.TEXT_SLIPPING)
	if after.length() < Tuning.SLIDE_STOP_SPEED and change.length() == 0.0:
		after = Vector2.ZERO
	var goal: Vector2 = sailor.deck_position + after * delta
	sailor.place(goal)
	# Stopped by the hull side or end. Hitting the side too fast means going over it.
	if not is_equal_approx(sailor.deck_position.x, goal.x):
		if absf(after.x) > Tuning.OVERBOARD_SPEED and state == State.PLAYING:
			sailor.go_overboard(signf(after.x))
			stats[ship.sailors.find(sailor)]["tumbles"] += 1
			_say(ship.sailors.find(sailor), Tuning.TEXT_OVERBOARD)
			_sound("splash_big")
			return
		after.x = 0.0
	if not is_equal_approx(sailor.deck_position.y, goal.y):
		after.y = 0.0
	sailor.slide_velocity = after


## Sailors are solid: two sailors cannot stand in the same place. This is
## what lets one player block another's way to the stern. Bots never push a
## player: they are the ones who step aside.
func _keep_sailors_apart() -> void:
	var count: int = ship.sailors.size()
	# The mast is solid: nobody walks through it.
	var clear: float = Tuning.MAST_RADIUS + Tuning.SAILOR_BODY_RADIUS
	for sailor in ship.sailors:
		var from_mast: Vector2 = sailor.deck_position - Tuning.MAST_SPOT
		if sailor.is_aboard() and from_mast.length() < clear:
			var away := from_mast.normalized() if from_mast.length() > 0.001 else Vector2.RIGHT
			sailor.place(Tuning.MAST_SPOT + away * clear)
	for i in count:
		for j in range(i + 1, count):
			var a = ship.sailors[i]
			var b = ship.sailors[j]
			if not a.is_aboard() or not b.is_aboard():
				continue
			var apart: Vector2 = b.deck_position - a.deck_position
			var overlap: float = 2.0 * Tuning.SAILOR_BODY_RADIUS - apart.length()
			if overlap > 0.0:
				var way := apart.normalized() if apart.length() > 0.001 else Vector2.RIGHT
				# A bot steps aside for a player; two players (or two bots) share the push.
				var a_share := 0.5
				if _is_player(i) and not _is_player(j):
					a_share = 0.0
				elif _is_player(j) and not _is_player(i):
					a_share = 1.0
				a.place(a.deck_position - way * overlap * a_share)
				b.place(b.deck_position + way * overlap * (1.0 - a_share))


## How many other sailors are already working on the leak next to this spot.
func _patch_workers(spot: Vector2) -> int:
	var others := 0
	for leak in ship.leaks:
		if spot.distance_to(leak.deck_position) <= Tuning.LEAK_PATCH_REACH:
			for i in ship.sailors.size():
				var other: Vector2 = ship.sailors[i].deck_position
				if other != spot and _was_action[i] \
						and other.distance_to(leak.deck_position) <= Tuning.LEAK_PATCH_REACH:
					others += 1
	return others


## A sailor shouts a line in his own voice (does nothing when sound is off).
func _say(index: int, text: String) -> void:
	if audio != null:
		audio.voice(index, text)


## Plays a sound once (does nothing when sound is off).
func _sound(sound: String, volume := 1.0, pitch := 1.0) -> void:
	if audio != null:
		audio.play(sound, volume, pitch)


## The storm begins: the start screen goes away and the clock starts.
func start_game() -> void:
	if state == State.READY:
		state = State.PLAYING
		hud.hide_start()
		hud.set_help_visible(true)
		hud.show_banner(Tuning.TEXT_SAIL_START)
		_sound("level_drum")


## The scores at the end: one line per sailor, with an award for whoever did
## most of each job.
func score_text() -> String:
	var awards := {"bailed": Tuning.AWARD_BAILER, "patched": Tuning.AWARD_PATCHER,
		"steered": Tuning.AWARD_STEERER, "tumbles": Tuning.AWARD_TUMBLER}
	var titles := []
	for i in stats.size():
		titles.append([])
	for what in awards:
		var best := 0
		for i in stats.size():
			if stats[i][what] > stats[best][what]:
				best = i
		if stats[best][what] > 0:
			titles[best].append(awards[what])
	var lines := []
	for i in stats.size():
		var line := "%s: %d leaks patched, %.0f litres bailed, %.0f s at the wheel" % [
			Tuning.SAILOR_NAMES[i], stats[i]["patched"], stats[i]["bailed"], stats[i]["steered"]]
		if titles[i].size() > 0:
			line += "   *" + ", ".join(titles[i]) + "*"
		lines.append(line)
	return "\n".join(lines)


## How far along the patching of the leak next to this spot is, 0 to 1.
func _patch_progress(spot: Vector2, delta: float) -> float:
	var most := 0.0
	for leak in ship.leaks:
		if spot.distance_to(leak.deck_position) <= Tuning.LEAK_PATCH_REACH:
			most = maxf(most, leak.patch_seconds + delta)
	return clampf(most / Tuning.LEAK_PATCH_SECONDS, 0.0, 1.0)


## What sailor i wants to do this step: from a player's controller or keyboard, or from a bot.
func _controls(index: int, claims: Dictionary, delta: float) -> Dictionary:
	if state == State.READY and not _is_player(index):
		# Before the storm the bots wait; the start screen is for the players to try things.
		return {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
	if all_bots or (bots_enabled and not _is_player(index)):
		return _bots[index].decide(index, ship, barrels, jesus, claims, delta, all_bots,
			all_bots or _player_hauling)
	if not _is_player(index):
		return {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
	if idle_seats.has(index):
		return {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
	if scripted_controls.has(index):
		return scripted_controls[index]
	var stick := _input_direction(index)
	# The stick works as seen on screen; turn it into the ship's own directions.
	var local: Vector3 = ship.global_transform.basis.transposed() * Vector3(stick.x, 0.0, stick.y)
	return {
		"move": Vector2(local.x, local.z).limit_length(1.0),
		"action": Input.is_joy_button_pressed(index, JOY_BUTTON_A)
			or (index == keyboard_sailor and Input.is_physical_key_pressed(KEY_SPACE)),
		"wake": Input.is_joy_button_pressed(index, JOY_BUTTON_Y)
			or (index == keyboard_sailor and Input.is_physical_key_pressed(KEY_ENTER)),
		"steer": stick.x,
	}


## The first seats belong to the players (as many as were chosen on the start
## screen); the seat the keyboard controls always counts as a player's too.
## A player's seat with nobody at its controller simply stands still.
func _is_player(index: int) -> bool:
	if idle_seats.size() > 0:
		return idle_seats.has(index)
	return not all_bots and (index < player_count() or index == keyboard_sailor)


## Stick direction as seen on screen: x = to the right, y = towards the camera.
func _input_direction(index: int) -> Vector2:
	var direction := Vector2(Input.get_joy_axis(index, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(index, JOY_AXIS_LEFT_Y))
	if direction.length() < Tuning.STICK_DEADZONE:
		direction = Vector2.ZERO
	direction += _digital_direction(
		Input.is_joy_button_pressed(index, JOY_BUTTON_DPAD_LEFT),
		Input.is_joy_button_pressed(index, JOY_BUTTON_DPAD_RIGHT),
		Input.is_joy_button_pressed(index, JOY_BUTTON_DPAD_UP),
		Input.is_joy_button_pressed(index, JOY_BUTTON_DPAD_DOWN))
	if index == keyboard_sailor:
		direction += _digital_direction(
			Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A),
			Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D),
			Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W),
			Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S))
	return direction.limit_length(1.0)


func _digital_direction(left: bool, right: bool, up: bool, down: bool) -> Vector2:
	return Vector2(float(right) - float(left), float(down) - float(up))


## The cartoon crew yells more often the worse things get.
func _shout_step(danger: float, delta: float) -> void:
	if danger < Tuning.DANGER_SHOUT_FROM:
		return
	_shout_clock += delta
	if _shout_clock < lerpf(Tuning.SHOUT_EVERY_SECONDS_LOW, Tuning.SHOUT_EVERY_SECONDS_HIGH, danger):
		return
	_shout_clock = 0.0
	var sailor = ship.sailors[_random.randi_range(0, ship.sailors.size() - 1)]
	var words: Array = Tuning.SHOUTS_HIGH if danger > Tuning.SHOUT_PANIC_FROM else Tuning.SHOUTS_LOW
	var line: String = words[_random.randi_range(0, words.size() - 1)]
	sailor.shout(line)
	_say(ship.sailors.find(sailor), line)


## Makes a new leak at a random spot that the sailors can reach.
## Game rule: a new leak opens at a random spot a sailor can reach, but never
## within patching reach of the steering oar's spot, so that at the oar the
## button always grabs the oar.
func spawn_leak():
	var limit := Sailor.walk_limit()
	leaks_spawned += 1
	var spot := Tuning.WHEEL_SPOT
	while spot.distance_to(Tuning.WHEEL_SPOT) <= Tuning.LEAK_PATCH_REACH:
		spot = Vector2(_random.randf_range(-limit.x, limit.x), _random.randf_range(-limit.y, limit.y))
	return ship.add_leak(spot)


## The jar this sailor is holding, or null.
func _barrel_held_by(sailor):
	for one in barrels:
		if one.holder == sailor:
			return one
	return null


## A loose jar nobody holds that a sailor standing here could catch, or null.
func _catchable_barrel(here: Vector2):
	for one in barrels:
		if one.loose and one.holder == null and one.touches(here):
			return one
	return null


## A set of big waves arrives now.
func start_big_waves() -> void:
	_sound("wave_crash", 0.9)
	_shake = 0.25
	_big_wave_clock = 0.0
	_big_wave_warned = false
	_big_wave_left = Tuning.BIG_WAVE_SECONDS


## The barrel breaks loose and rolls off in a random direction.
func loosen_barrel() -> void:
	for one in barrels:
		if not one.loose:
			one.break_loose(Vector2.RIGHT.rotated(_random.randf_range(0.0, TAU)))
			return


## Jesus wakes: the storm goes quiet. Never a punishment, always the hopeful ending.
func wake_jesus() -> void:
	if state != State.PLAYING:
		return
	jesus.asleep = false
	state = State.CALMING
	ended_by = "calm"
	_state_clock = 0.0
	for leak in ship.leaks:
		leak.queue_free()
	ship.leaks.clear()
	hud.show_banner(Tuning.TEXT_CALM_TITLE)
	_sound("calm_chord")
	_sound("voice_peace", Tuning.VOICE_VOLUME)


func _end(title: String, body: String) -> void:
	state = State.ENDED
	hud.show_ending(title, body % Hud.time_text(play_seconds), score_text())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_START:
				if state == State.ENDED:
					get_tree().reload_current_scene()
				elif state == State.READY:
					start_game()
			# On the start screen: the shoulder buttons set the number of
			# disciples, X the number of them the computer plays.
			JOY_BUTTON_LEFT_SHOULDER:
				choose_crew(crew_size - 1, bot_count)
			JOY_BUTTON_RIGHT_SHOULDER:
				choose_crew(crew_size + 1, bot_count)
			JOY_BUTTON_X:
				choose_crew(crew_size, (bot_count + 1) % crew_size)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_TAB:
			switch_keyboard_sailor()
		KEY_ENTER:
			if state == State.ENDED:
				get_tree().reload_current_scene()
			elif state == State.READY:
				start_game()
		KEY_H:
			hud.set_help_visible(not hud.is_help_visible())
		KEY_F1:
			_details_shown = not _details_shown
			hud.set_details_visible(_details_shown)
		# Test keys for trying the game alone.
		KEY_L:
			if state == State.PLAYING:
				spawn_leak()
		KEY_K:
			start_big_waves()
		KEY_O:
			if state == State.PLAYING:
				loosen_barrel()
		KEY_1, KEY_KP_1:
			choose_crew(1, bot_count)
		KEY_2, KEY_KP_2:
			choose_crew(2, bot_count)
		KEY_3, KEY_KP_3:
			choose_crew(3, bot_count)
		KEY_4, KEY_KP_4:
			choose_crew(4, bot_count)
		KEY_B:
			if state == State.READY:
				# On the start screen B sets how many disciples the computer plays.
				choose_crew(crew_size, (bot_count + 1) % crew_size)
			else:
				bots_enabled = not bots_enabled
				hud.show_banner("Bots on" if bots_enabled else "Bots off")
		KEY_EQUAL, KEY_KP_ADD:
			storm_speed = minf(storm_speed * 2.0, 16.0)
			hud.show_banner("Storm speed x%.1f" % storm_speed)
		KEY_MINUS, KEY_KP_SUBTRACT:
			storm_speed = maxf(storm_speed * 0.5, 0.25)
			hud.show_banner("Storm speed x%.1f" % storm_speed)


## Tab key: hand the keyboard to the next sailor.
func switch_keyboard_sailor() -> void:
	keyboard_sailor = (keyboard_sailor + 1) % ship.sailors.size()
	_update_keyboard_marker()


func _update_keyboard_marker() -> void:
	for i in ship.sailors.size():
		ship.sailors[i].set_keyboard_marker(i == keyboard_sailor and not all_bots)


## The small print behind F1: the physics numbers.
func details_text() -> String:
	var heel: float = ship.heel_degrees()
	return "Heel %.1f degrees %s, pitch %.1f degrees\n" % [absf(heel),
			"right" if heel > 0.05 else ("left" if heel < -0.05 else ""), ship.pitch_degrees()] \
		+ "Draft %.2f m, lowest edge %.2f m above the sea\n" % [ship.draft(), ship.freeboard()] \
		+ "Water pushed aside %.0f kg, total mass %.0f kg\n" % [ship.displaced_water_mass, ship.total_mass()] \
		+ "Open leaks %d letting in %.1f litres per second\n" % [ship.leaks.size(), ship.leak_inflow * 1000.0] \
		+ "Over the edge %.1f litres per second\n" % (ship.rim_inflow * 1000.0) \
		+ "Waves %.2f m high, storm speed x%.1f" % [ship.sea.amplitude * 2.0, storm_speed]


func _process(delta: float) -> void:
	_quit_step(delta)
	var danger: float = ship.danger()
	hud.show_state(danger, ship.water_danger(), ship.water_volume * 1000.0, storm_level, play_seconds,
		ship.heading_error(), ship.sea.direction,
		Vector2(-ship.global_transform.basis.z.x, -ship.global_transform.basis.z.z),
		jesus.mood_text(), details_text())
	if audio != null:
		var fastest := 0.0
		for one in barrels:
			if one.loose:
				fastest = maxf(fastest, one.velocity.length())
		audio.set_scene(state == State.READY or ended_by == "calm" or state == State.ENDED,
			maxf(danger, Storm.strength(storm_level) * 0.7), Storm.strength(storm_level) if state != State.READY else 0.0,
			fastest, ship.sail_out, ship.leaks.size())
	_weather_step(delta)
	# The steering oar swings with the stick while someone holds it, and its handle lights up.
	var swing: float = -ship.steer_input * deg_to_rad(Tuning.WHEEL_TURN_DEGREES) if _wheel_held else 0.0
	_wheel.rotation.y = move_toward(_wheel.rotation.y, swing, delta * 2.0)
	_wheel_glow.visible = _wheel_held


## Looks only: the sky darkens with the storm, rain and lightning come at
## higher levels, and everything clears when the storm is calmed.
func _weather_step(delta: float) -> void:
	var calm := state == State.CALMING or ended_by == "calm" or state == State.READY
	var storm := 0.0 if calm else Storm.strength(storm_level)
	_storm_look = move_toward(_storm_look, storm, delta * 0.5)
	var top: Color = Tuning.SKY_TOP_COLOR.lerp(Tuning.SKY_STORM_TOP_COLOR, _storm_look)
	var horizon: Color = Tuning.SKY_HORIZON_COLOR.lerp(Tuning.SKY_STORM_HORIZON_COLOR, _storm_look)
	_sky.sky_top_color = top
	_sky.sky_horizon_color = horizon
	_sky.ground_horizon_color = horizon
	_sky.ground_bottom_color = top
	_environment.fog_light_color = horizon
	_environment.ambient_light_energy = lerpf(0.5, 0.4, _storm_look)
	_sun.light_energy = move_toward(_sun.light_energy, lerpf(0.85, 0.3, _storm_look), delta * 3.0)
	_rain.emitting = not calm and storm_level >= Tuning.RAIN_FROM_LEVEL
	if not calm and state == State.PLAYING and storm_level >= Tuning.LIGHTNING_FROM_LEVEL:
		_lightning_clock += delta
		if _lightning_clock >= Tuning.LIGHTNING_EVERY_SECONDS:
			_lightning_clock = _random.randf_range(0.0, Tuning.LIGHTNING_EVERY_SECONDS * 0.5)
			_sun.light_energy = Tuning.LIGHTNING_FLASH_ENERGY
			_sound("thunder%d" % _random.randi_range(1, 3))
			_shake = 0.18
			_show_lightning()
	_sea_view.show_sea(ship.sea, _storm_look)
	_environment.fog_density = lerpf(Tuning.FOG_FAIR, Tuning.FOG_STORM, _storm_look)
	# The camera sits low astern on the start screen and after the calm, and
	# glides up to the high view for the storm.
	var low_view := state == State.READY or ended_by == "calm"
	_camera_high = move_toward(_camera_high, 0.0 if low_view else 1.0, delta / Tuning.CAMERA_GLIDE_SECONDS)
	var ease_in := smoothstep(0.0, 1.0, _camera_high)
	# The surroundings follow the boat as the wind drives it across the lake.
	var boat := Vector3(ship.global_position.x, 0.0, ship.global_position.z)
	_follow.position = _follow.position.lerp(boat, minf(delta * 3.0, 1.0))
	var grid: float = Tuning.WATER_PLANE_SIZE / Tuning.SEA_MESH_CELLS
	_sea_view.position = Vector3(snappedf(boat.x, grid), Tuning.WATER_LEVEL, snappedf(boat.z, grid))
	# A thump (thunder, a big wave, a barrel) shakes the picture for a moment.
	_shake = move_toward(_shake, 0.0, delta * 0.6)
	var jolt := Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0), 0.0) * _shake
	# When the ship goes down the camera pulls back, to show the great fish.
	_camera_sink = move_toward(_camera_sink, 1.0 if ended_by == "sunk" else 0.0, delta / Tuning.CAMERA_GLIDE_SECONDS)
	var ease_out := smoothstep(0.0, 1.0, _camera_sink)
	_camera.look_at_from_position(_follow.position + Tuning.CAMERA_START_POSITION.lerp(Tuning.CAMERA_POSITION, ease_in)
			.lerp(Tuning.CAMERA_SINK_POSITION, ease_out) + jolt,
		_follow.position + Tuning.CAMERA_START_LOOK_AT.lerp(Tuning.CAMERA_LOOK_AT, ease_in)
			.lerp(Tuning.CAMERA_SINK_LOOK_AT, ease_out))
	# Lightning shows for a blink; stars and moon come out when the storm has been stilled.
	_bolt_left = maxf(_bolt_left - delta, 0.0)
	_bolt.visible = _bolt_left > 0.0
	_night_sky.visible = ended_by == "calm"
	# Spray flies where the hull's edge comes close to the waves.
	var margin: float = ship.edge_margin()
	_spray.emitting = margin < Tuning.SPRAY_FROM_MARGIN and state != State.READY and ship.visible
	_spray.global_position = ship.global_transform * ship.lowest_edge_point()


func _build_world() -> void:
	_sky = ProceduralSkyMaterial.new()
	_sky.sky_top_color = Tuning.SKY_TOP_COLOR
	_sky.sky_horizon_color = Tuning.SKY_HORIZON_COLOR
	_sky.ground_horizon_color = Tuning.SKY_HORIZON_COLOR
	_sky.ground_bottom_color = Tuning.SKY_TOP_COLOR
	_sky.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = _sky
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color.WHITE
	_environment.ambient_light_energy = 0.5
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.25
	_environment.glow_hdr_threshold = 1.3
	_environment.fog_enabled = true
	_environment.fog_light_color = Tuning.SKY_HORIZON_COLOR
	_environment.fog_density = 0.008
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Tuning.SUN_ROTATION_DEGREES
	_sun.shadow_enabled = true
	_sun.light_color = Tuning.SUN_COLOR
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)

	# Everything around the boat rides along with it: the sea, the hills, the rain, the camera.
	_follow = Node3D.new()
	add_child(_follow)
	_camera = Camera3D.new()
	_camera.fov = Tuning.CAMERA_FOV
	_follow.add_child(_camera)
	_camera.look_at_from_position(Tuning.CAMERA_POSITION, Tuning.CAMERA_LOOK_AT)

	_sea_view = SeaView.new()
	add_child(_sea_view)
	_build_sky_extras()

	# The hills around the lake, far off on every side.
	var hills := 14
	for i in hills:
		var angle := TAU * i / hills
		var far: float = Tuning.HILL_DISTANCE * (1.0 + 0.12 * sin(i * 2.7))
		Models.hill(_follow, Vector3(cos(angle) * far, -1.0, sin(angle) * far), 22.0 + 8.0 * sin(i * 1.9),
			7.0 + 4.0 * cos(i * 3.1), Tuning.HILL_COLORS[i % Tuning.HILL_COLORS.size()])

	# Rain: thin streaks falling over the ship.
	_rain = CPUParticles3D.new()
	_rain.amount = 900
	_rain.lifetime = 1.0
	_rain.emitting = false
	_rain.position = Vector3(0.0, 9.0, 0.0)
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9.0, 0.5, 9.0)
	_rain.direction = Vector3(0.15, -1.0, 0.25)
	_rain.spread = 3.0
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 11.0
	_rain.initial_velocity_max = 13.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.015, 0.35, 0.015)
	_rain.mesh = drop
	var drop_material := StandardMaterial3D.new()
	drop_material.albedo_color = Color(0.8, 0.85, 1.0, 0.6)
	drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain.material_override = drop_material
	_follow.add_child(_rain)


## Looks only: a jagged bolt of lightning striking the water near the boat.
func _show_lightning() -> void:
	var strike := _follow.position + Vector3(_random.randf_range(-8.0, 8.0), 0.0, _random.randf_range(-11.0, -4.0))
	var mesh: ImmediateMesh = _bolt.mesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var x := strike.x
	for i in 13:
		var y := 26.0 * (1.0 - i / 12.0)
		x += _random.randf_range(-0.9, 0.9) if i < 12 else 0.0
		mesh.surface_add_vertex(Vector3(x - 0.09, y, strike.z))
		mesh.surface_add_vertex(Vector3(x + 0.09, y, strike.z))
	mesh.surface_end()
	_bolt_left = 0.18


## Looks only: the lightning bolt, spray at the hull's edge, and the stars
## and moon of the calm night.
func _build_sky_extras() -> void:
	_bolt = MeshInstance3D.new()
	_bolt.mesh = ImmediateMesh.new()
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(1.0, 1.0, 0.9)
	white.emission_enabled = true
	white.emission = Color(1.0, 1.0, 0.9)
	white.emission_energy_multiplier = 4.0
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt.material_override = white
	_bolt.visible = false
	add_child(_bolt)

	_spray = CPUParticles3D.new()
	_spray.amount = 60
	_spray.lifetime = 0.7
	_spray.emitting = false
	_spray.direction = Vector3.UP
	_spray.spread = 45.0
	_spray.initial_velocity_min = 2.0
	_spray.initial_velocity_max = 4.5
	_spray.gravity = Vector3(0.0, -Tuning.GRAVITY, 0.0)
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.3, 0.05, 0.8)
	var drop := SphereMesh.new()
	drop.radius = 0.06
	drop.height = 0.12
	_spray.mesh = drop
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Tuning.FOAM_COLOR
	_spray.material_override = foam
	add_child(_spray)

	_night_sky = Node3D.new()
	_night_sky.visible = false
	_follow.add_child(_night_sky)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.97, 0.85)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.97, 0.85)
	glow.emission_energy_multiplier = 2.0
	glow.disable_fog = true
	for i in 70:
		var star := Models.ball(_night_sky, _random.randf_range(0.25, 0.6), Color.WHITE,
			Vector3(_random.randf_range(-150.0, 150.0), _random.randf_range(25.0, 110.0), -160.0))
		star.material_override = glow
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var moon := Models.ball(_night_sky, 9.0, Color.WHITE, Vector3(45.0, 60.0, -165.0))
	moon.material_override = glow
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Looks only: the steering oar on the starboard quarter. Its handle lights
## up while a sailor holds it, and the oar swings as they steer.
func _build_wheel() -> void:
	var spot: Vector2 = Tuning.WHEEL_SPOT
	var fork_z: float = spot.y + Tuning.HELM_FORK_ASTERN
	var fork := Vector3(HullShape.half_beam(), HullShape.top_y_at(fork_z), fork_z)
	var made := Models.steering_oar(helm_handle_spot() - fork)
	var root: Node3D = made[0]
	root.position = fork
	ship.add_child(root)
	_wheel = made[1]
	_wheel_glow = made[2]


## Looks only: where the steering oar's handle is, in the ship's own
## directions: in front of a sailor standing at the steering spot, at
## about chest height.
static func helm_handle_spot() -> Vector3:
	var spot: Vector2 = Tuning.WHEEL_SPOT
	return Vector3(spot.x + Tuning.HELM_HAND_REACH,
		HullShape.inner_bottom_y(spot.x) + Tuning.HELM_HAND_HEIGHT, spot.y)
