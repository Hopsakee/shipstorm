extends Node3D
## One sailor. A sailor is not a physics body: it has a spot on the deck
## (measured in the ship's own left-right / front-back directions) and the
## ship feels the sailor's weight at that spot.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")

## Spot on the deck: x = metres to starboard (right), y = metres towards the stern.
var deck_position := Vector2.ZERO
## Seconds since this sailor's last scoop with the bucket.
var bail_clock := 0.0
var _marker: MeshInstance3D
var _shout: Label3D
var _shout_left := 0.0


func setup(index: int) -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Tuning.SAILOR_RADIUS
	capsule.height = Tuning.SAILOR_HEIGHT
	body.mesh = capsule
	body.position.y = Tuning.SAILOR_HEIGHT * 0.5
	var material := StandardMaterial3D.new()
	material.albedo_color = Tuning.SAILOR_COLORS[index % Tuning.SAILOR_COLORS.size()]
	body.material_override = material
	add_child(body)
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
	_shout.position.y = Tuning.SAILOR_HEIGHT + Tuning.SAILOR_RADIUS * 3.0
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
	place(deck_position + direction.limit_length(1.0) * Tuning.SAILOR_WALK_SPEED * delta)


## The point, in the ship's own coordinates, where this sailor's weight acts.
func center_of_mass_local() -> Vector3:
	return position + Vector3(0.0, Tuning.SAILOR_COM_HEIGHT, 0.0)


func set_keyboard_marker(shown: bool) -> void:
	_marker.visible = shown


## Shows a shout above the sailor's head for a short while.
func shout(text: String) -> void:
	_shout.text = text
	_shout.visible = true
	_shout_left = Tuning.SHOUT_SECONDS


func is_shouting() -> bool:
	return _shout_left > 0.0


func _process(delta: float) -> void:
	if _shout_left > 0.0:
		_shout_left -= delta
		if _shout_left <= 0.0:
			_shout.visible = false
