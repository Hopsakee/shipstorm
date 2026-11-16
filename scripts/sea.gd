extends RefCounted
## The sea surface: flat water with one travelling wave on it (linear wave
## theory, see physics_laws.gd). The storm sets how high the wave is.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")

## Half the height from trough to crest, in metres. 0 = flat water.
var amplitude := 0.0
## How far the wave has travelled, as an angle (it grows by omega every second).
var phase := 0.0
## The way the waves travel right now (x, z), length 1.
var direction: Vector2 = Tuning.WAVE_DIRECTION
## The way they will travel once the wind has finished shifting.
var target_direction: Vector2 = Tuning.WAVE_DIRECTION


func advance(delta: float) -> void:
	# The waves swing round to the new wind direction at a steady pace.
	var left := direction.angle_to(target_direction)
	var step := deg_to_rad(Tuning.WIND_TURN_DEGREES_PER_SECOND) * delta
	direction = direction.rotated(clampf(left, -step, step)).normalized()
	phase = fmod(phase + Laws.wave_angular_speed(Tuning.WAVE_LENGTH, Tuning.GRAVITY) * delta, TAU)


## Height of the sea surface at a place in the world (x, z).
## The wind shifts: the waves will swing round by this many degrees.
func shift_wind(degrees: float) -> void:
	target_direction = target_direction.rotated(deg_to_rad(degrees)).normalized()


func height_at(x: float, z: float) -> float:
	if amplitude <= 0.0:
		return Tuning.WATER_LEVEL
	return Tuning.WATER_LEVEL + Laws.wave_height(amplitude, Tuning.WAVE_LENGTH,
		direction.x * x + direction.y * z, phase)
