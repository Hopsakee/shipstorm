extends Node3D
## One leak: a round hole in the bottom of the hull. Water comes in through
## it as long as the hole lies below the sea surface (see the Torricelli law
## in physics_laws.gd). A sailor standing next to it can patch it by holding
## the patch button. The leak is shown by a red ring, a bobbing red arrow
## above it, and a jet of water.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Models = preload("res://scripts/models.gd")

## Spot in the ship: x = metres to starboard (right), y = metres towards the stern.
var deck_position := Vector2.ZERO
## How many seconds a sailor has been patching this leak without letting go.
var patch_seconds := 0.0
## How high the water spouts from the hole right now, in metres.
var jet_height := 0.0
var _post: MeshInstance3D
var _jet: CPUParticles3D
var _bob := 0.0


func setup(spot: Vector2) -> void:
	deck_position = spot
	position = Vector3(spot.x, HullShape.inner_bottom_y(spot.x), spot.y)
	# A red ring on the floor around the hole, and a red arrow bobbing above
	# it that stays visible when the hole is under water.
	Models.ring(self, 0.16, 0.24, Tuning.LEAK_COLOR, Vector3(0.0, 0.03, 0.0))
	_post = Models.tube(self, Tuning.LEAK_POST_RADIUS * 2.5, 0.0, Tuning.LEAK_POST_HEIGHT * 0.5,
		Tuning.LEAK_COLOR, Vector3(0.0, Tuning.LEAK_POST_HEIGHT * 1.6, 0.0))
	# The jet of water spouting from the hole: drops thrown up at the speed
	# Torricelli's law gives, falling back under gravity.
	_jet = CPUParticles3D.new()
	_jet.amount = 36
	_jet.emitting = false
	_jet.direction = Vector3.UP
	_jet.spread = 7.0
	_jet.gravity = Vector3(0.0, -Tuning.GRAVITY, 0.0)
	var drop := SphereMesh.new()
	drop.radius = Tuning.LEAK_JET_RADIUS
	drop.height = Tuning.LEAK_JET_RADIUS * 2.0
	_jet.mesh = drop
	var jet_material := StandardMaterial3D.new()
	jet_material.albedo_color = Tuning.LEAK_JET_COLOR
	_jet.material_override = jet_material
	add_child(_jet)
	_update_post()


## Area of the hole in square metres (area of a circle, pi * r^2).
static func hole_area() -> float:
	return PI * Tuning.LEAK_HOLE_RADIUS * Tuning.LEAK_HOLE_RADIUS


## One time step of patching. `workers` is how many sailors are next to this
## leak holding the patch button: two sailors patch twice as fast. When
## nobody works on it the patching starts over.
## Returns true when the leak is patched.
func patch_step(workers: int, delta: float) -> bool:
	patch_seconds = patch_seconds + delta * workers if workers > 0 else 0.0
	_update_post()
	return patch_seconds >= Tuning.LEAK_PATCH_SECONDS


## Looks only: the jet from the hole is as high as the law says it can rise.
## A deeper hole spouts higher, a hole above the sea does not spout.
func show_jet(height: float) -> void:
	jet_height = height
	_jet.emitting = height > 0.01
	if height > 0.01:
		# Thrown up at v = sqrt(2 g h), a drop rises to h and is back down after 2 v / g seconds.
		var speed := sqrt(2.0 * Tuning.GRAVITY * height)
		_jet.initial_velocity_min = speed * 0.9
		_jet.initial_velocity_max = speed
		_jet.lifetime = maxf(2.0 * speed / Tuning.GRAVITY, 0.1)


## Looks only: the red arrow shrinks while the leak is being patched, and bobs up and down.
func _update_post() -> void:
	var left := 1.0 - clampf(patch_seconds / Tuning.LEAK_PATCH_SECONDS, 0.0, 1.0)
	_post.scale = Vector3.ONE * maxf(left, 0.1)


func _process(delta: float) -> void:
	_bob += delta * 5.0
	_post.position.y = Tuning.LEAK_POST_HEIGHT * 1.6 + sin(_bob) * 0.08
