extends Node3D
## The game. It builds the scene (sea, ship, crew, barrel, wheel, Jesus,
## camera, weather, display, sound) and runs the rules: the storm grows in
## steps, leaks appear, the barrel breaks loose, sailors (players or bots)
## walk, patch, bail, steer, push the barrel and may wake Jesus. The game
## ends calm when Jesus is woken, or gently when the ship goes down.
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

enum State { READY, PLAYING, CALMING, SINKING, ENDED }

# Settings a test or playtest may change before the game is added to the scene.
var all_bots := false          # true: every sailor is a bot, nobody plays
var bots_enabled := true       # false: seats without a player stand still
var personalities := [Bot.Personality.DILIGENT, Bot.Personality.DILIGENT,
	Bot.Personality.DILIGENT, Bot.Personality.DILIGENT]
var random_seed := 0           # 0 = different every time
var sound_enabled := true
var skip_intro := false        # true: no start screen, the storm begins at once

var ship: RigidBody3D
var barrel
var jesus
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
var _barrel_clock := 0.0
var _state_clock := 0.0
var _big_wave_left := 0.0        # seconds the current set of big waves still lasts
var _big_wave_clock := 0.0       # seconds since the last set
var _big_wave_warned := false
var _base_amplitude := 0.0       # wave amplitude from the storm level alone
var _burst_amplitude := 0.0      # extra amplitude from a set of big waves
var _was_action: Array = []      # whether each sailor held the action button last step
var _steer_call_clock := 0.0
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
var _storm_look := 0.0           # how stormy the sky and sea look right now, 0..1
var _wheel_held := false


func _ready() -> void:
	if random_seed != 0:
		_random.seed = random_seed
	_build_world()
	ship = Ship.new()
	ship.rotation.y = deg_to_rad(_random.randf_range(-1.0, 1.0) * Tuning.START_HEADING_OFFSET_DEGREES)
	if is_zero_approx(ship.rotation.y):
		ship.rotation.y = deg_to_rad(Tuning.START_HEADING_OFFSET_DEGREES)
	add_child(ship)
	barrel = Barrel.new()
	barrel.setup()
	ship.add_cargo(barrel)
	jesus = Jesus.new()
	jesus.setup()
	ship.add_cargo(jesus)
	_build_wheel()
	for i in ship.sailors.size():
		var bot := Bot.new()
		bot.personality = personalities[i]
		_bots.append(bot)
	hud = Hud.new()
	add_child(hud)
	hud.set_details_visible(false)
	if sound_enabled:
		audio = GameAudio.new()
		add_child(audio)
	_base_amplitude = Storm.wave_amplitude(1)
	ship.sea.amplitude = _base_amplitude
	for i in ship.sailors.size():
		_was_action.append(false)
		stats.append({"patched": 0, "bailed": 0.0, "steered": 0.0, "tumbles": 0})
	if all_bots or skip_intro:
		state = State.PLAYING
	else:
		state = State.READY
		hud.show_start()
		hud.set_help_visible(false)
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
	var wait: float = Tuning.FIRST_LEAK_SECONDS if leaks_spawned == 0 else Storm.leak_interval(storm_level)
	if _leak_clock >= wait:
		_leak_clock = 0.0
		if ship.leaks.size() < Tuning.LEAK_MAX_COUNT:
			spawn_leak()

	# The barrel breaks loose now and then.
	if not barrel.loose and storm_level >= Tuning.BARREL_FIRST_LEVEL:
		_barrel_clock += delta * storm_speed
		if _barrel_clock >= Tuning.BARREL_LOOSE_INTERVAL:
			loosen_barrel()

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
		if audio != null:
			audio.play_sunk()


## Everything the sailors do in one time step.
func _crew_step(delta: float) -> void:
	var count: int = ship.sailors.size()
	var claims := {}
	var holding := []
	var pushes := []
	var waking := false
	var steered := false
	var floor_pull: Vector3 = ship.floor_gravity()
	# A bot that is already on a job keeps it, so bots do not snatch jobs from each other.
	for i in count:
		if all_bots or (bots_enabled and not _is_player(i)):
			var held = _bots[i].held_job()
			if held != null and not claims.has(held) and (held is String or ship.leaks.has(held)):
				claims[held] = i
	for i in count:
		var sailor = ship.sailors[i]
		var controls := _controls(i, claims, delta)
		var is_bot := not _is_player(i)
		# A sailor who was knocked over by the barrel cannot do anything for a moment.
		sailor.knocked_left = maxf(sailor.knocked_left - delta, 0.0)
		if sailor.knocked_left > 0.0:
			controls = {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
		var pressed_now: bool = controls["action"] and not _was_action[i]
		_was_action[i] = controls["action"]
		var here: Vector2 = sailor.deck_position
		var near_leak := false
		for leak in ship.leaks:
			if here.distance_to(leak.deck_position) <= Tuning.LEAK_PATCH_REACH:
				near_leak = true
		var at_wheel: bool = here.distance_to(Tuning.WHEEL_SPOT) <= Tuning.WHEEL_REACH
		var steering: bool = controls["action"] and not near_leak and at_wheel
		sailor.bail_clock = minf(sailor.bail_clock + delta, Tuning.BAIL_SCOOP_SECONDS)
		var doing := ""
		if steering:
			# Holding the wheel: the stick steers instead of walking.
			if not steered:
				ship.steer_input = controls["steer"]
				steered = true
				stats[i]["steered"] += delta
			doing = Tuning.TEXT_STEERING
			if controls["steer"] < -0.2:
				doing = Tuning.TEXT_STEERING_LEFT
			elif controls["steer"] > 0.2:
				doing = Tuning.TEXT_STEERING_RIGHT
			# Holding the wheel is also holding on: no slipping.
			sailor.slide_velocity = Vector2.ZERO
		else:
			sailor.walk(controls["move"], delta)
			_slide_step(sailor, floor_pull, delta)
			if barrel.loose and barrel.touches(sailor.deck_position):
				if controls["move"].length() > 0.1:
					pushes.append(controls["move"].limit_length(1.0))
				elif barrel.velocity.length() > Tuning.BARREL_KNOCK_SPEED and sailor.knocked_left <= 0.0:
					# The rolling barrel bowls the sailor over and carries them along.
					sailor.knocked_left = Tuning.KNOCKED_SECONDS
					sailor.slide_velocity = barrel.velocity
					sailor.flash_activity(Tuning.TEXT_KNOCKED)
					stats[i]["tumbles"] += 1
		holding.append(controls["action"] and near_leak)
		if controls["action"] and near_leak:
			var together := _patch_workers(here) > 0
			doing = (Tuning.TEXT_PATCHING_TOGETHER if together else Tuning.TEXT_PATCHING) \
				% roundi(_patch_progress(here, delta) * 100.0)
		# Bailing: every press of the button is a scoop, so the faster you hit it
		# the faster the water goes. Holding it down also works, but is the slowest.
		# A bot scoops at its own steady pace.
		if is_bot and controls["action"]:
			var pace: float = Tuning.BOT_BAIL_SCOOPS_PER_SECOND \
				* (0.5 if _bots[i].personality == Bot.Personality.LAZY else 1.0)
			pressed_now = sailor.bail_clock >= 1.0 / pace
		if controls["action"] and not near_leak and not at_wheel \
				and scoop_allowed(sailor.bail_clock, pressed_now):
			# One scoop with the bucket where the sailor stands.
			sailor.bail_clock = 0.0
			var scoop: float = ship.bail(sailor.deck_position)
			if scoop > 0.0:
				sailor.count_scoop(scoop)
				stats[i]["bailed"] += scoop * 1000.0
				if audio != null:
					audio.scoop_plop(sailor.bail_rate())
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
			elif near_jesus:
				doing = Tuning.TEXT_HINT_WAKE
		sailor.show_activity(doing)
	_keep_sailors_apart()
	_wheel_held = steered
	for workers in ship.patch_leaks(holding, delta):
		for worker in workers:
			stats[worker]["patched"] += 1
		if audio != null:
			audio.patched_ding()
	# With players in the game the bots leave the wheel alone, but they do call for it.
	_steer_call_clock += delta
	if not all_bots and bots_enabled and not steered and ship.sea.amplitude > 0.0 \
			and absf(rad_to_deg(ship.heading_error())) > Tuning.BOT_STEER_FROM_DEGREES \
			and _steer_call_clock >= Tuning.BOT_CALL_STEER_SECONDS and state == State.PLAYING:
		_steer_call_clock = 0.0
		for i in count:
			if not _is_player(i):
				ship.sailors[i].shout(Tuning.TEXT_CALL_STEER)
				break
	barrel.step(delta, ship.global_transform.basis, pushes)
	if jesus.wake_step(waking, delta):
		wake_jesus()


## Game rule: may a sailor scoop now? Holding the button gives one scoop per
## BAIL_SCOOP_SECONDS; a fresh press of the button already after BAIL_TAP_SECONDS.
static func scoop_allowed(seconds_since_last_scoop: float, pressed_now: bool) -> bool:
	return seconds_since_last_scoop >= Tuning.BAIL_SCOOP_SECONDS \
		or (pressed_now and seconds_since_last_scoop >= Tuning.BAIL_TAP_SECONDS)


## Slipping: on a deck that leans too far for the feet to grip, a sailor
## slides downhill (Coulomb friction) until the lean eases or the hull side stops them.
func _slide_step(sailor, floor_pull: Vector3, delta: float) -> void:
	var before: Vector2 = sailor.slide_velocity
	var change: Vector2 = Laws.sliding_acceleration(Vector2(floor_pull.x, floor_pull.y), floor_pull.z,
		Tuning.DECK_GRIP, before) * delta
	var after := before + change
	# Friction can stop a slide but never turns it round.
	if before.length() > 0.0 and after.dot(before) <= 0.0:
		after = Vector2.ZERO
	if before == Vector2.ZERO and after.length() > 0.0:
		sailor.flash_activity(Tuning.TEXT_SLIPPING)
		stats[ship.sailors.find(sailor)]["tumbles"] += 1
	if after.length() < Tuning.SLIDE_STOP_SPEED and change.length() == 0.0:
		after = Vector2.ZERO
	var goal: Vector2 = sailor.deck_position + after * delta
	sailor.place(goal)
	# Stopped by the hull side or end.
	if not is_equal_approx(sailor.deck_position.x, goal.x):
		after.x = 0.0
	if not is_equal_approx(sailor.deck_position.y, goal.y):
		after.y = 0.0
	sailor.slide_velocity = after


## Sailors are solid: two sailors cannot stand in the same place. This is
## what lets one player block another's way to the stern. Bots never push a
## player: they are the ones who step aside.
func _keep_sailors_apart() -> void:
	var count: int = ship.sailors.size()
	for i in count:
		for j in range(i + 1, count):
			var a = ship.sailors[i]
			var b = ship.sailors[j]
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


## The storm begins: the start screen goes away and the clock starts.
func start_game() -> void:
	if state == State.READY:
		state = State.PLAYING
		hud.hide_start()
		hud.set_help_visible(true)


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
	if all_bots or (bots_enabled and not _is_player(index)):
		return _bots[index].decide(index, ship, barrel, jesus, claims, delta, all_bots)
	if not _is_player(index):
		return {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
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


## A seat has a player when its gamepad is plugged in, or when the keyboard controls it.
func _is_player(index: int) -> bool:
	return not all_bots and (index == keyboard_sailor or Input.get_connected_joypads().has(index))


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
	sailor.shout(words[_random.randi_range(0, words.size() - 1)])
	if audio != null:
		audio.shout_blip()


## Makes a new leak at a random spot that the sailors can reach.
func spawn_leak():
	var limit := Sailor.walk_limit()
	leaks_spawned += 1
	return ship.add_leak(Vector2(_random.randf_range(-limit.x, limit.x),
		_random.randf_range(-limit.y, limit.y)))


## A set of big waves arrives now.
func start_big_waves() -> void:
	_big_wave_clock = 0.0
	_big_wave_warned = false
	_big_wave_left = Tuning.BIG_WAVE_SECONDS


## The barrel breaks loose and rolls off in a random direction.
func loosen_barrel() -> void:
	_barrel_clock = 0.0
	barrel.break_loose(Vector2.RIGHT.rotated(_random.randf_range(0.0, TAU)))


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
	if audio != null:
		audio.play_calm()


func _end(title: String, body: String) -> void:
	state = State.ENDED
	hud.show_ending(title, body % Hud.time_text(play_seconds), score_text())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		if state == State.ENDED:
			get_tree().reload_current_scene()
		elif state == State.READY:
			start_game()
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
		KEY_B:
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
	var danger: float = ship.danger()
	hud.show_state(danger, ship.water_danger(), ship.water_volume * 1000.0, storm_level, play_seconds,
		ship.heading_error(), ship.sea.direction,
		Vector2(-ship.global_transform.basis.z.x, -ship.global_transform.basis.z.z),
		jesus.mood_text(), details_text())
	if audio != null:
		audio.danger = danger
	_weather_step(delta)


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
			if audio != null:
				audio.thunder()
	_sea_view.show_sea(ship.sea, _storm_look)
	# The wheel turns with the stick, and a yellow ring lights up while a sailor holds it.
	_wheel_glow.visible = _wheel_held
	_wheel.rotation.z = -deg_to_rad(ship.steer_input * Tuning.WHEEL_TURN_DEGREES)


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
	_environment.fog_enabled = true
	_environment.fog_light_color = Tuning.SKY_HORIZON_COLOR
	_environment.fog_density = 0.008
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Tuning.SUN_ROTATION_DEGREES
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)

	var camera := Camera3D.new()
	camera.fov = Tuning.CAMERA_FOV
	add_child(camera)
	camera.look_at_from_position(Tuning.CAMERA_POSITION, Tuning.CAMERA_LOOK_AT)

	_sea_view = SeaView.new()
	add_child(_sea_view)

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
	add_child(_rain)


## Looks only: the wheel on its post, with a yellow ring that shows when it is held.
func _build_wheel() -> void:
	var spot: Vector2 = Tuning.WHEEL_SPOT
	var made := Models.wheel()
	var root: Node3D = made[0]
	root.position = Vector3(spot.x, ship.sailors[0].position.y, spot.y)
	ship.add_child(root)
	_wheel = made[1]
	_wheel_glow = Models.ring(root, 0.33, 0.39, Tuning.WHEEL_HELD_COLOR, _wheel.position, Vector3(90.0, 0.0, 0.0))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Tuning.WHEEL_HELD_COLOR
	glow.emission_enabled = true
	glow.emission = Tuning.WHEEL_HELD_COLOR
	glow.emission_energy_multiplier = 2.0
	_wheel_glow.material_override = glow
	_wheel_glow.visible = false
