extends Node3D
## One sailor. A sailor is not a physics body: it has a spot on the deck
## (measured in the ship's own left-right / front-back directions) and the
## ship feels the sailor's weight at that spot.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Models = preload("res://scripts/models.gd")

## Sent each time this sailor throws a scoop of water overboard.
signal scooped(volume: float)

## Spot on the deck: x = metres to starboard (right), y = metres towards the stern.
var deck_position := Vector2.ZERO
## Seconds since this sailor's last scoop with the bucket.
var bail_clock := 0.0
## Seconds since this sailor last made a working noise (a hammer blow, a heave on a rope).
var work_clock := 0.0
## How fast the sailor is sliding over a leaning deck, in m/s (zero = standing firm).
var slide_velocity := Vector2.ZERO
## Seconds left in which a knocked-over sailor cannot do anything.
var knocked_left := 0.0
## Seconds of climbing still needed to get back aboard (0 = aboard).
var overboard_left := 0.0
## Which side the sailor went over: +1 = starboard, -1 = port.
var overboard_side := 1.0
## The handle of the steering oar while this sailor holds it (null = not steering).
## Looks only: the figure then faces the handle and reaches for it with both hands.
var helm: Node3D = null
var _scoops: Array = []   # the scoops of the last second: [seconds ago, cubic metres]
var _marker: MeshInstance3D
var _model: Node3D
var _splash: CPUParticles3D
var _walking := 0.0        # how fast the sailor walked this step, 0..1
var _facing := 0.0         # the way the figure looks, as an angle
var _step_clock := 0.0
var _dip := 0.0            # the quick bow a sailor makes with each scoop
var _shout: Label3D
var _activity: Label3D
var _flash_text := ""
var _flash_left := 0.0
var _shout_left := 0.0


func setup(index: int) -> void:
	_model = Models.person(Tuning.SAILOR_COLORS[index % Tuning.SAILOR_COLORS.size()], true)
	add_child(_model)
	# Water flung overboard with every scoop.
	_splash = CPUParticles3D.new()
	_splash.emitting = false
	_splash.one_shot = true
	_splash.explosiveness = 0.9
	_splash.amount = 14
	_splash.lifetime = 0.7
	_splash.position.y = Tuning.SAILOR_HEIGHT * 0.6
	_splash.spread = 18.0
	_splash.initial_velocity_min = 4.0
	_splash.initial_velocity_max = 5.5
	_splash.gravity = Vector3(0.0, -Tuning.GRAVITY, 0.0)
	var drop := SphereMesh.new()
	drop.radius = 0.07
	drop.height = 0.14
	_splash.mesh = drop
	var drop_material := StandardMaterial3D.new()
	drop_material.albedo_color = Tuning.SPLASH_COLOR
	_splash.material_override = drop_material
	add_child(_splash)
	# Small white ball above the head: shows which sailor the keyboard controls.
	_marker = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = Tuning.SAILOR_RADIUS * 0.5
	ball.height = Tuning.SAILOR_RADIUS
	_marker.mesh = ball
	_marker.position.y = Tuning.SAILOR_HEIGHT + Tuning.SAILOR_RADIUS
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = Tuning.KEYBOARD_MARKER_COLOR
	_marker.material_override = marker_material
	_marker.visible = false
	add_child(_marker)
	# Cartoon shout text above the head.
	_shout = Label3D.new()
	_shout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_shout.no_depth_test = true
	_shout.font_size = Tuning.LABEL_FONT_SIZE
	_shout.outline_size = Tuning.LABEL_OUTLINE_SIZE
	_shout.position.y = Tuning.SAILOR_HEIGHT + Tuning.SAILOR_RADIUS * 4.5
	# What the sailor is doing right now ("Patching 60%"), just above the head.
	_activity = Label3D.new()
	_activity.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_activity.no_depth_test = true
	_activity.font_size = Tuning.LABEL_FONT_SIZE
	_activity.outline_size = Tuning.LABEL_OUTLINE_SIZE
	_activity.modulate = Tuning.ACTIVITY_COLOR
	_activity.position.y = Tuning.SAILOR_HEIGHT + Tuning.SAILOR_RADIUS * 2.5
	_activity.visible = false
	add_child(_activity)
	_shout.visible = false
	add_child(_shout)


## Half the size of the area a sailor may walk in (x = sideways, y = lengthways).
static func walk_limit() -> Vector2:
	return Vector2(Tuning.HULL_BEAM * 0.5 - Tuning.DECK_EDGE_MARGIN,
		Tuning.HULL_LENGTH * 0.5 - Tuning.DECK_EDGE_MARGIN)


## Puts the sailor on a spot in the ship, kept away from the hull sides.
func place(spot: Vector2) -> void:
	var limit := walk_limit()
	deck_position = Vector2(clampf(spot.x, -limit.x, limit.x), clampf(spot.y, -limit.y, limit.y))
	# Sailors stand on the rounded inside of the hull, so they stand higher near the sides.
	position = Vector3(deck_position.x, HullShape.inner_bottom_y(deck_position.x), deck_position.y)


## Walks in a direction (length 0..1) for a time step. Distance = speed * time.
func walk(direction: Vector2, delta: float) -> void:
	_walking = direction.limit_length(1.0).length()
	if _walking > 0.1:
		_facing = atan2(-direction.x, -direction.y)
	place(deck_position + direction.limit_length(1.0) * Tuning.SAILOR_WALK_SPEED * delta)


## The point, in the ship's own coordinates, where this sailor's weight acts.
func center_of_mass_local() -> Vector3:
	return position + Vector3(0.0, Tuning.SAILOR_COM_HEIGHT, 0.0)


func set_keyboard_marker(shown: bool) -> void:
	_marker.visible = shown


## Is the sailor in the ship (true) or in the water beside it (false)?
func is_aboard() -> bool:
	return overboard_left <= 0.0


## The sailor goes over the side into the water.
func go_overboard(side: float) -> void:
	overboard_side = side
	overboard_left = Tuning.OVERBOARD_SECONDS
	slide_velocity = Vector2.ZERO
	knocked_left = 0.0
	shout(Tuning.TEXT_OVERBOARD)


## Shows a shout above the sailor's head for a short while.
func shout(text: String) -> void:
	_shout.text = text
	_shout.visible = true
	_shout_left = Tuning.SHOUT_SECONDS


## Shows what the sailor is doing right now above the head ("" = nothing).
## A short message set with flash_activity is shown first while it lasts.
func show_activity(text: String) -> void:
	var shown := _flash_text if _flash_left > 0.0 else text
	_activity.text = shown
	_activity.visible = shown != ""


## Remembers a scoop of water, for the litres-per-second readout.
func count_scoop(volume: float) -> void:
	_scoops.append([0.0, volume])
	# The water flies over the nearest side.
	var side := 1.0 if deck_position.x >= 0.0 else -1.0
	_splash.direction = Vector3(side, 1.1, 0.0)
	_splash.restart()
	_dip = 1.0
	scooped.emit(volume)


## How fast this sailor is bailing right now: the water scooped in the last
## second, in cubic metres per second.
func bail_rate() -> float:
	var total := 0.0
	for scoop in _scoops:
		total += scoop[1]
	return total


## Shows a short message above the head for a moment, like "Bailed 12 litres".
func flash_activity(text: String) -> void:
	_flash_text = text
	_flash_left = Tuning.ACTIVITY_FLASH_SECONDS


## The text above the sailor's head right now ("" = nothing).
func activity_text() -> String:
	return _activity.text if _activity.visible else ""


## The words of the shout above the sailor's head right now ("" = not shouting).
func shout_text() -> String:
	return _shout.text if _shout_left > 0.0 else ""


func is_shouting() -> bool:
	return _shout_left > 0.0


func _process(delta: float) -> void:
	for scoop in _scoops:
		scoop[0] += delta
	while _scoops.size() > 0 and _scoops[0][0] > 1.0:
		_scoops.pop_front()
	_flash_left = maxf(_flash_left - delta, 0.0)
	_animate(delta)
	if _shout_left > 0.0:
		_shout_left -= delta
		if _shout_left <= 0.0:
			_shout.visible = false


## Looks only: the little figure turns the way it walks, waddles while
## walking, bows with each scoop, leans when it slips and lies flat when
## the barrel has knocked it over.
func _animate(delta: float) -> void:
	_step_clock += delta * 11.0 * _walking
	_dip = maxf(_dip - delta * 5.0, 0.0)
	var steering := helm != null and is_aboard() and is_inside_tree() and helm.is_inside_tree()
	if steering:
		var toward: Vector3 = get_parent().to_local(helm.global_position) - position
		if Vector2(toward.x, toward.z).length() > 0.05:
			_facing = atan2(-toward.x, -toward.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, _facing, minf(delta * 12.0, 1.0))
	var lying := knocked_left > 0.0 and is_aboard()
	var sliding := slide_velocity.length() > 0.3
	var lean := -1.45 if lying else (-0.5 if sliding else 0.0)
	_model.rotation.x = lerp_angle(_model.rotation.x, lean - _dip * 0.5, minf(delta * 14.0, 1.0))
	_model.rotation.z = sin(_step_clock) * 0.13 * _walking
	_model.position.y = absf(sin(_step_clock)) * 0.07 * _walking + (0.2 if lying else 0.0)
	_walking = move_toward(_walking, 0.0, delta * 6.0)
	_reach_for_helm(steering)


## Looks only: while steering, both arms reach out to the oar's handle, one
## hand on each side of it; otherwise they hang at the sides.
func _reach_for_helm(steering: bool) -> void:
	for side in [-1.0, 1.0]:
		var shoulder: Node3D = _model.get_node("LeftShoulder" if side < 0.0 else "RightShoulder")
		if not steering:
			shoulder.rotation = Models.arm_rest_rotation(side)
			continue
		var across: Vector3 = _model.global_basis.x.normalized()
		var hand: Vector3 = helm.global_position + across * side * Tuning.HELM_HAND_APART * 0.5
		var toward: Vector3 = hand - shoulder.global_position
		if toward.length() < 0.01:
			continue
		# Point the arm (which hangs along the shoulder's -y) at the hand's spot.
		var up: Vector3 = _model.global_basis.y.normalized()
		if absf(toward.normalized().dot(up)) > 0.99:
			up = _model.global_basis.z.normalized()
		shoulder.global_basis = Basis.looking_at(toward, up) * Basis(Vector3.RIGHT, PI * 0.5)
