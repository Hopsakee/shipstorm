extends RigidBody3D
## The ship: a rigid body in Godot's built-in 3D physics. Godot only does the
## bookkeeping of motion (Newton's second law). Every force on the ship is
## computed here from the laws in physics_laws.gd:
##   - the hull's own weight,
##   - the weight of each sailor at the spot where the sailor stands,
##   - the upward push of the water on every wet hull cell (Archimedes),
##   - the braking of the water on every wet hull cell (damping).
## Floating, heeling and righting follow from these; there is no separate
## stability formula.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const Sailor = preload("res://scripts/sailor.gd")

var sailors: Array = []
## Mass of the water the hull pushes aside right now (kg). Updated every physics step.
var displaced_water_mass := 0.0
var _cells: PackedVector3Array


func _init() -> void:
	var size := hull_size()
	mass = Tuning.HULL_MASS
	# Switch off everything Godot would add by itself, so only our laws act.
	gravity_scale = 0.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = Laws.box_inertia(Tuning.HULL_MASS, size)
	_cells = Laws.make_box_cells(size, Tuning.HULL_CELL_SIZE)
	_build_hull_model()
	var first := -(Tuning.SAILOR_COUNT - 1) * 0.5 * Tuning.SAILOR_START_SPACING
	for i in Tuning.SAILOR_COUNT:
		var sailor := Sailor.new()
		sailor.setup(i)
		sailor.place(Vector2(0.0, first + i * Tuning.SAILOR_START_SPACING))
		add_child(sailor)
		sailors.append(sailor)
	# Start at the depth where the ship floats in balance, so it does not bob at the start.
	position = Vector3(0.0, Tuning.WATER_LEVEL + Tuning.HULL_DEPTH * 0.5 - expected_draft(), 0.0)


## Hull box size as (beam, depth, length): x = sideways, y = up, z = lengthways.
static func hull_size() -> Vector3:
	return Vector3(Tuning.HULL_BEAM, Tuning.HULL_DEPTH, Tuning.HULL_LENGTH)


static func total_mass() -> float:
	return Tuning.HULL_MASS + Tuning.SAILOR_COUNT * Tuning.SAILOR_MASS


## Draft (depth of the keel under water) that Archimedes predicts for the level ship.
static func expected_draft() -> float:
	return Laws.box_equilibrium_draft(total_mass(), Tuning.WATER_DENSITY,
		Tuning.HULL_LENGTH, Tuning.HULL_BEAM)


func _physics_process(_delta: float) -> void:
	# Weight of the hull, acting at the hull's centre.
	var force := Laws.weight_force(Tuning.HULL_MASS, Tuning.GRAVITY)
	var turning := Vector3.ZERO
	# Weight of each sailor, acting where the sailor stands.
	for sailor in sailors:
		var arm: Vector3 = global_transform.basis * sailor.center_of_mass_local()
		var sailor_weight := Laws.weight_force(Tuning.SAILOR_MASS, Tuning.GRAVITY)
		force += sailor_weight
		turning += Laws.torque(arm, sailor_weight)
	# Water: buoyancy and damping on every wet hull cell.
	var water := Laws.hull_water_forces(global_transform, linear_velocity, angular_velocity,
		_cells, Tuning.HULL_CELL_SIZE, Tuning.WATER_LEVEL, Tuning.WATER_DENSITY,
		Tuning.GRAVITY, Tuning.WATER_DAMPING_RATE)
	force += water["force"]
	turning += water["torque"]
	displaced_water_mass = water["displaced_mass"]
	apply_central_force(force)
	apply_torque(turning)


## Heel in degrees. Positive = starboard (right) side down, negative = port (left) side down.
func heel_degrees() -> float:
	return rad_to_deg(asin(clampf(-global_transform.basis.x.y, -1.0, 1.0)))


## Pitch in degrees. Positive = bow down.
func pitch_degrees() -> float:
	return rad_to_deg(asin(clampf(global_transform.basis.z.y, -1.0, 1.0)))


## Depth of the middle of the keel below the water surface, in metres.
func draft() -> float:
	return Tuning.WATER_LEVEL - (global_transform * Vector3(0.0, -Tuning.HULL_DEPTH * 0.5, 0.0)).y


func _build_hull_model() -> void:
	var size := hull_size()
	var t: float = Tuning.HULL_WALL_THICKNESS
	var bottom := -size.y * 0.5
	# Floor slab from the keel up to the deck, then four thin walls.
	_add_box(Vector3(size.x, Tuning.DECK_HEIGHT, size.z),
		Vector3(0.0, bottom + Tuning.DECK_HEIGHT * 0.5, 0.0), Tuning.DECK_COLOR)
	var wall_height: float = size.y - Tuning.DECK_HEIGHT
	var wall_y: float = bottom + Tuning.DECK_HEIGHT + wall_height * 0.5
	for side in [-1.0, 1.0]:
		_add_box(Vector3(t, wall_height, size.z),
			Vector3(side * (size.x - t) * 0.5, wall_y, 0.0), Tuning.HULL_COLOR)
		_add_box(Vector3(size.x, wall_height, t),
			Vector3(0.0, wall_y, side * (size.z - t) * 0.5), Tuning.HULL_COLOR)


func _add_box(box_size: Vector3, at: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = box_size
	instance.mesh = box
	instance.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	instance.material_override = material
	add_child(instance)
