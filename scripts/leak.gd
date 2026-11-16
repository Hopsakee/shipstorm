extends Node3D
## One leak: a round hole in the bottom of the hull. Water comes in through
## it as long as the hole lies below the sea surface (see the Torricelli law
## in physics_laws.gd). A sailor standing next to it can patch it by holding
## the patch button. The leak is shown as a red post so it stays visible
## when it is under water.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")

## Spot in the ship: x = metres to starboard (right), y = metres towards the stern.
var deck_position := Vector2.ZERO
## How many seconds a sailor has been patching this leak without letting go.
var patch_seconds := 0.0
## How high the water spouts from the hole right now, in metres.
var jet_height := 0.0
var _post: MeshInstance3D
var _jet: MeshInstance3D


func setup(spot: Vector2) -> void:
	deck_position = spot
	position = Vector3(spot.x, HullShape.inner_bottom_y(spot.x), spot.y)
	_post = MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = Tuning.LEAK_POST_RADIUS
	cylinder.bottom_radius = Tuning.LEAK_POST_RADIUS
	cylinder.height = Tuning.LEAK_POST_HEIGHT
	_post.mesh = cylinder
	var material := StandardMaterial3D.new()
	material.albedo_color = Tuning.LEAK_COLOR
	_post.material_override = material
	add_child(_post)
	# The jet of water spouting from the hole.
	_jet = MeshInstance3D.new()
	var spout := CylinderMesh.new()
	spout.top_radius = Tuning.LEAK_JET_RADIUS * 0.3
	spout.bottom_radius = Tuning.LEAK_JET_RADIUS
	spout.height = 1.0
	_jet.mesh = spout
	var jet_material := StandardMaterial3D.new()
	jet_material.albedo_color = Tuning.LEAK_JET_COLOR
	_jet.material_override = jet_material
	_jet.visible = false
	add_child(_jet)
	_update_post()


## Area of the hole in square metres (area of a circle, pi * r^2).
static func hole_area() -> float:
	return PI * Tuning.LEAK_HOLE_RADIUS * Tuning.LEAK_HOLE_RADIUS


## One time step of patching. `worked_on` says whether a sailor is next to
## this leak and holding the patch button. Letting go starts over.
## Returns true when the leak is patched.
func patch_step(worked_on: bool, delta: float) -> bool:
	patch_seconds = patch_seconds + delta if worked_on else 0.0
	_update_post()
	return patch_seconds >= Tuning.LEAK_PATCH_SECONDS


## Looks only: the jet from the hole is as high as the law says it can rise.
## A deeper hole spouts higher, a hole above the sea does not spout.
func show_jet(height: float) -> void:
	jet_height = height
	_jet.visible = height > 0.01
	_jet.scale.y = maxf(height, 0.01)
	_jet.position.y = height * 0.5


## Looks only: the post shrinks while the leak is being patched.
func _update_post() -> void:
	var left := 1.0 - clampf(patch_seconds / Tuning.LEAK_PATCH_SECONDS, 0.0, 1.0)
	var height: float = Tuning.LEAK_POST_HEIGHT * maxf(left, 0.05)
	_post.scale.y = height / Tuning.LEAK_POST_HEIGHT
	_post.position.y = height * 0.5
