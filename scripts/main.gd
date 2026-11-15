extends Node3D
## The game scene for milestone 1: flat water, a grey-box ship, four sailors,
## a fixed camera, and a small text readout of the physics numbers.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")

var ship: RigidBody3D
var keyboard_sailor := 0
var _readout: Label
var _bar: ProgressBar
var _bar_text: Label
var _leak_clock := 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_build_world()
	ship = Ship.new()
	add_child(ship)
	_update_keyboard_marker()


func _physics_process(delta: float) -> void:
	for i in ship.sailors.size():
		ship.sailors[i].walk(_input_direction(i), delta)
	# Patching: a sailor next to a leak holds the patch button.
	var holding := []
	for i in ship.sailors.size():
		holding.append(_patch_button_held(i))
	ship.patch_leaks(holding, delta)
	# A new leak appears at a steady pace (the storm timer will speed this up later).
	_leak_clock += delta
	if _leak_clock >= Tuning.LEAK_SPAWN_SECONDS:
		_leak_clock = 0.0
		if ship.leaks.size() < Tuning.LEAK_MAX_COUNT:
			spawn_leak()
	# Temporary test key, until bailing exists: E takes water out.
	if Input.is_physical_key_pressed(KEY_E):
		ship.add_water(-Tuning.TEST_KEY_WATER_RATE * delta)


func _process(_delta: float) -> void:
	_readout.text = readout_text()
	_bar.value = bar_value()
	_bar_text.text = bar_text()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_TAB:
		switch_keyboard_sailor()
	# Temporary test key: L makes a leak right now.
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_L:
		spawn_leak()


## Makes a new leak at a random spot that the sailors can reach.
func spawn_leak():
	var limit: Vector2 = ship.sailors[0].walk_limit()
	return ship.add_leak(Vector2(_random.randf_range(-limit.x, limit.x),
		_random.randf_range(-limit.y, limit.y)))


## Patch button: A on gamepad i for sailor i, Space for the keyboard sailor.
func _patch_button_held(index: int) -> bool:
	return Input.is_joy_button_pressed(index, JOY_BUTTON_A) \
		or (index == keyboard_sailor and Input.is_physical_key_pressed(KEY_SPACE))


## Tab key: hand the keyboard to the next sailor.
func switch_keyboard_sailor() -> void:
	keyboard_sailor = (keyboard_sailor + 1) % ship.sailors.size()
	_update_keyboard_marker()


func _update_keyboard_marker() -> void:
	for i in ship.sailors.size():
		ship.sailors[i].set_keyboard_marker(i == keyboard_sailor)


## Walking direction for one sailor: x = to the right of the screen (starboard),
## y = towards the camera (stern). Gamepad number i drives sailor number i;
## the keyboard drives the sailor chosen with Tab.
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


func readout_text() -> String:
	var heel: float = ship.heel_degrees()
	var side := "level"
	if heel > 0.05:
		side = "to the right (starboard)"
	elif heel < -0.05:
		side = "to the left (port)"
	return "Heel: %.1f degrees %s\n" % [absf(heel), side] \
		+ "Draft: %.3f m\n" % ship.draft() \
		+ "Water pushed aside: %.0f kg   Ship + crew: %.0f kg\n" % [
			ship.displaced_water_mass, ship.total_mass()] \
		+ "Keyboard controls sailor %d (white ball). Tab = next sailor.\n" % (keyboard_sailor + 1) \
		+ "Move: arrow keys or WASD. Gamepads 1-4 move sailors 1-4 (left stick or d-pad).\n" \
		+ "Patch a leak (red post): stand next to it and hold Space, or A on the gamepad.\n" \
		+ "Test keys: L makes a leak now, hold E to take water out.\n" \
		+ leak_text()


func leak_text() -> String:
	return "Open leaks: %d, letting in %.1f litres per second" % [
		ship.leaks.size(), ship.leak_inflow * 1000.0]


## The water bar: 0 = dry ship, 1 = full to the brim.
func bar_value() -> float:
	return ship.water_fill_fraction()


func bar_text() -> String:
	return "Water in the ship: %.0f litres (%.0f%% full)" % [
		ship.water_volume * 1000.0, ship.water_fill_fraction() * 100.0]


func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Tuning.SKY_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.5
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Tuning.SUN_ROTATION_DEGREES
	add_child(sun)

	var camera := Camera3D.new()
	camera.fov = Tuning.CAMERA_FOV
	add_child(camera)
	camera.look_at_from_position(Tuning.CAMERA_POSITION, Tuning.CAMERA_LOOK_AT)

	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(Tuning.WATER_PLANE_SIZE, Tuning.WATER_PLANE_SIZE)
	water.mesh = plane
	water.position.y = Tuning.WATER_LEVEL
	var water_material := StandardMaterial3D.new()
	water_material.albedo_color = Tuning.WATER_COLOR
	water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.material_override = water_material
	add_child(water)

	var layer := CanvasLayer.new()
	add_child(layer)
	_readout = Label.new()
	_readout.position = Vector2(16, 12)
	_readout.add_theme_color_override("font_color", Color.BLACK)
	layer.add_child(_readout)

	# The water bar, bottom middle of the screen.
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Tuning.BAR_SIZE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Tuning.BAR_COLOR
	var back := StyleBoxFlat.new()
	back.bg_color = Tuning.BAR_BACK_COLOR
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	_bar_text = Label.new()
	_bar_text.add_theme_color_override("font_color", Color.BLACK)
	_bar_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_child(_bar_text)
	box.add_child(_bar)
	layer.add_child(box)
