extends Node3D
## The great fish that comes when the ship goes down, as in the story of
## Jonah. It rises from the deep ahead of the bow with its mouth opening,
## glides over the sinking ship, closes its mouth around it and dives again.
## Looks only: it changes nothing about how or when the ship sinks. Its path
## is a set piece, not physics. All its numbers are in tuning.gd.

const Tuning = preload("res://scripts/tuning.gd")
const Models = preload("res://scripts/models.gd")

## Seconds since the fish appeared.
var seconds := 0.0
var _ship: Node3D
var _toward_stern := Vector3.BACK   # the way the fish swims: from the bow to the stern
var _tilt: Node3D
var _upper: Node3D
var _lower: Node3D


## The fish appears for this ship. Call once, after adding the fish to the scene.
func start(ship: Node3D) -> void:
	_ship = ship
	var stern: Vector3 = ship.global_transform.basis.z
	stern.y = 0.0
	if stern.length() > 0.01:
		_toward_stern = stern.normalized()
	var made := Models.great_fish(Tuning.GREAT_FISH_SIZE)
	_tilt = made[0]
	_upper = made[1]
	_lower = made[2]
	add_child(_tilt)
	_pose()


## True once the mouth has closed around the ship.
func has_swallowed() -> bool:
	return seconds >= Tuning.GREAT_FISH_RISE_SECONDS + Tuning.GREAT_FISH_GULP_SECONDS


## How far the mouth is open right now: 0 = shut, 1 = wide open.
func mouth_open() -> float:
	var rise: float = Tuning.GREAT_FISH_RISE_SECONDS
	var gulp: float = Tuning.GREAT_FISH_GULP_SECONDS
	if seconds < rise:
		return smoothstep(0.3, 1.0, seconds / rise)
	return 1.0 - smoothstep(0.7, 1.0, (seconds - rise) / gulp)


## How high the corner of the mouth is above the still water (negative = under it).
func height() -> float:
	return global_position.y - Tuning.WATER_LEVEL


func _physics_process(delta: float) -> void:
	seconds += delta
	_pose()


## Puts the fish where it belongs at this moment of its swim.
func _pose() -> void:
	var rise: float = Tuning.GREAT_FISH_RISE_SECONDS
	var gulp: float = Tuning.GREAT_FISH_GULP_SECONDS
	var head := Models.great_fish_head_length(Tuning.GREAT_FISH_SIZE)
	var half_ship: float = Tuning.HULL_LENGTH * 0.5 + Tuning.PROW_LENGTH
	# Where the corner of the mouth is along the ship's length (0 = amidships,
	# plus = towards the stern) at the four moments of the swim.
	var at_surface := -(half_ship + head + 1.0)
	var at_start: float = at_surface - Tuning.GREAT_FISH_START_BACK
	var at_gulp := half_ship * 0.35
	var at_end: float = at_gulp + Tuning.GREAT_FISH_DIVE_ON
	var floating: float = Tuning.GREAT_FISH_FLOAT_HEIGHT
	var along: float
	var up: float
	var nose: float
	if seconds < rise:
		var part := smoothstep(0.0, 1.0, seconds / rise)
		along = lerpf(at_start, at_surface, part)
		up = lerpf(-Tuning.GREAT_FISH_START_DEPTH, floating, part)
		nose = lerpf(Tuning.GREAT_FISH_NOSE_UP_DEGREES, 0.0, part)
	elif seconds < rise + gulp:
		var part := smoothstep(0.0, 1.0, (seconds - rise) / gulp)
		along = lerpf(at_surface, at_gulp, part)
		up = floating
		nose = 0.0
	else:
		var part := smoothstep(0.0, 1.0, (seconds - rise - gulp) / Tuning.GREAT_FISH_DIVE_SECONDS)
		along = lerpf(at_gulp, at_end, part)
		up = lerpf(floating, -Tuning.GREAT_FISH_DIVE_DEPTH, part)
		nose = lerpf(0.0, -Tuning.GREAT_FISH_NOSE_DOWN_DEGREES, minf(part * 2.0, 1.0))
	var middle := Vector3(_ship.global_position.x, Tuning.WATER_LEVEL, _ship.global_position.z)
	global_transform = Transform3D(Basis.looking_at(_toward_stern), middle + _toward_stern * along + Vector3.UP * up)
	_tilt.rotation_degrees.x = nose
	var open := mouth_open()
	_upper.rotation_degrees.x = Tuning.GREAT_FISH_JAW_DEGREES * open
	_lower.rotation_degrees.x = -0.5 * Tuning.GREAT_FISH_JAW_DEGREES * open
