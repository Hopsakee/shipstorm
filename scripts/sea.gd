extends RefCounted
## The sea surface: flat water with one travelling wave on it (linear wave
## theory, see physics_laws.gd). The storm sets how high the wave is.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")

## Half the height from trough to crest, in metres. 0 = flat water.
var amplitude := 0.0
## How far the wave has travelled, as an angle (it grows by omega every second).
var phase := 0.0


func advance(delta: float) -> void:
	phase = fmod(phase + Laws.wave_angular_speed(Tuning.WAVE_LENGTH, Tuning.GRAVITY) * delta, TAU)


## Height of the sea surface at a place in the world (x, z).
func height_at(x: float, z: float) -> float:
	if amplitude <= 0.0:
		return Tuning.WATER_LEVEL
	var direction: Vector2 = Tuning.WAVE_DIRECTION
	return Tuning.WATER_LEVEL + Laws.wave_height(amplitude, Tuning.WAVE_LENGTH,
		direction.x * x + direction.y * z, phase)
