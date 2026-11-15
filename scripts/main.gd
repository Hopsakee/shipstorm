extends Node3D
## The game scene for milestone 1: flat water, a grey-box ship, four sailors,
## a fixed camera, and a small text readout of the physics numbers.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")

var ship: RigidBody3D
var keyboard_sailor := 0
var _readout: Label


func _ready() -> void:
	_build_world()
	ship = Ship.new()
	add_child(ship)
	_update_keyboard_marker()


func _physics_process(delta: float) -> void:
	for i in ship.sailors.size():
		ship.sailors[i].walk(_input_direction(i), delta)


func _process(_delta: float) -> void:
	_readout.text = readout_text()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_TAB:
		switch_keyboard_sailor()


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
			ship.displaced_water_mass, Ship.total_mass()] \
		+ "Keyboard controls sailor %d (white ball). Tab = next sailor.\n" % (keyboard_sailor + 1) \
		+ "Move: arrow keys or WASD. Gamepads 1-4 move sailors 1-4 (left stick or d-pad)."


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
