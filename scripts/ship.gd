extends RigidBody3D
## The ship: a rigid body in Godot's built-in 3D physics. Godot only does the
## bookkeeping of motion (Newton's second law). Every force on the ship is
## computed here from the laws in physics_laws.gd:
##   - the hull's own weight,
##   - the weight of each sailor at the spot where the sailor stands,
##   - the upward push of the water on every wet hull cell (Archimedes),
##   - the braking of the water on every wet hull cell (damping),
##   - the weight of the water inside the hull, which lies level and so
##     gathers on the low side (hydrostatic equilibrium).
## Leaks let water in through holes in the hull (Torricelli's law).
## Floating, heeling and righting follow from these; there is no separate
## stability formula.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Leak = preload("res://scripts/leak.gd")

var sailors: Array = []
## The open leaks.
var leaks: Array = []
## Water coming in through all leaks together right now, in m^3 per second.
var leak_inflow := 0.0
## Mass of the water the hull pushes aside right now (kg). Updated every physics step.
var displaced_water_mass := 0.0
## Water inside the hull, in cubic metres (1 m^3 = 1000 litres = 1000 kg).
var water_volume := 0.0
## Normally true. Tests set it to false to compare with water that cannot
## flow (as if frozen in place), to prove what the flowing does.
var water_can_flow := true
## Where the inside water's centre of mass is, in the ship's own directions.
var water_center_local := Vector3.ZERO
var _cells: PackedVector3Array         # buoyancy cells of the hull
var _cell_parts: PackedFloat32Array    # which part of each cell is really hull (the edge is curved)
var _inner_cells: PackedVector3Array   # cells of the open space inside the hull
var _inner_parts: PackedFloat32Array
var _capacity := 0.0                   # m^3 of water that fits inside, brim-full
var _surface_height := 0.0             # height of the inside water surface above the ship's centre
var _surface_normal := Vector3.UP      # "straight up" as seen from the ship
var _surface_mesh := ImmediateMesh.new()


func _init() -> void:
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
	inertia = Laws.box_inertia(Tuning.HULL_MASS, hull_size())
	var low := Vector3(-HullShape.half_beam(), HullShape.keel_y(), -Tuning.HULL_LENGTH * 0.5)
	var high := Vector3(HullShape.half_beam(), HullShape.top_y(), Tuning.HULL_LENGTH * 0.5)
	var hull := Laws.make_shaped_cells(low, high, Tuning.HULL_CELL, Tuning.HULL_CELL_SAMPLES,
		HullShape.is_in_hull)
	_cells = hull["centers"]
	_cell_parts = hull["parts"]
	var inner := Laws.make_shaped_cells(low, high, Tuning.HULL_CELL, Tuning.HULL_CELL_SAMPLES,
		HullShape.is_in_inner_space)
	_inner_cells = inner["centers"]
	_inner_parts = inner["parts"]
	for part in _inner_parts:
		_capacity += part * _cell_volume()
	_build_hull_model()
	_build_water_surface_model()
	_build_sea_mask()
	var first := -(Tuning.SAILOR_COUNT - 1) * 0.5 * Tuning.SAILOR_START_SPACING
	for i in Tuning.SAILOR_COUNT:
		var sailor := Sailor.new()
		sailor.setup(i)
		sailor.place(Vector2(0.0, first + i * Tuning.SAILOR_START_SPACING))
		add_child(sailor)
		sailors.append(sailor)
	# Start at the depth where the ship floats in balance, so it does not bob at the start.
	position = Vector3(0.0, Tuning.WATER_LEVEL - HullShape.keel_y() - expected_draft(), 0.0)


## The box the hull fits in, as (beam, depth, length): x = sideways, y = up, z = lengthways.
static func hull_size() -> Vector3:
	return Vector3(Tuning.HULL_BEAM, Tuning.HULL_DEPTH, Tuning.HULL_LENGTH)


static func _cell_volume() -> float:
	return Tuning.HULL_CELL.x * Tuning.HULL_CELL.y * Tuning.HULL_CELL.z


## How much water fits inside the hull, filled to the brim, in cubic metres.
func water_capacity() -> float:
	return _capacity


## Mass of hull and crew, without any water inside.
static func dry_mass() -> float:
	return Tuning.HULL_MASS + Tuning.SAILOR_COUNT * Tuning.SAILOR_MASS


func water_mass() -> float:
	return Laws.displaced_mass(water_volume, Tuning.WATER_DENSITY)


## Mass of hull, crew and the water inside.
func total_mass() -> float:
	return dry_mass() + water_mass()


## Draft (depth of the keel under water) that Archimedes predicts for the
## level ship with a given amount of water inside.
static func expected_draft(inside_water_mass := 0.0) -> float:
	return HullShape.draft_for_mass(dry_mass() + inside_water_mass)


## Pours water in (positive) or takes it out (negative), in cubic metres.
## The hull cannot hold less than nothing or more than brim-full.
func add_water(volume: float) -> void:
	water_volume = clampf(water_volume + volume, 0.0, _capacity)


## 0 = dry, 1 = full to the brim.
func water_fill_fraction() -> float:
	return water_volume / _capacity


## Makes a new hole in the hull bottom at a spot in the ship
## (x = metres to starboard, y = metres towards the stern).
func add_leak(spot: Vector2):
	var leak := Leak.new()
	leak.setup(spot)
	add_child(leak)
	leaks.append(leak)
	return leak


## One time step of patching. `holding[i]` says whether sailor i holds the
## patch button. A leak is worked on when such a sailor stands within reach.
## Patched leaks disappear. Returns how many leaks were patched this step.
func patch_leaks(holding: Array, delta: float) -> int:
	var patched := 0
	for leak in leaks.duplicate():
		var worked_on := false
		for i in sailors.size():
			if holding[i] and sailors[i].deck_position.distance_to(leak.deck_position) \
					<= Tuning.LEAK_PATCH_REACH:
				worked_on = true
		if leak.patch_step(worked_on, delta):
			leaks.erase(leak)
			leak.queue_free()
			patched += 1
	return patched


## Water coming in through one leak right now, in m^3 per second (Torricelli).
func leak_flow(leak) -> float:
	var hole_height: float = (global_transform * leak.position).y
	var inside_level := -INF
	if water_volume > 0.0:
		inside_level = global_position.y + _surface_height
	return Laws.hole_inflow(Leak.hole_area(), Tuning.LEAK_DISCHARGE_COEFFICIENT,
		Tuning.WATER_LEVEL, inside_level, hole_height, Tuning.GRAVITY)


func _physics_process(delta: float) -> void:
	# Leaks: water runs in through every hole that lies below the sea surface.
	leak_inflow = 0.0
	for leak in leaks:
		leak_inflow += leak_flow(leak)
	add_water(leak_inflow * delta)
	var basis := global_transform.basis
	# Weight of the hull, acting at the hull's centre of mass.
	var force := Laws.weight_force(Tuning.HULL_MASS, Tuning.GRAVITY)
	var turning := Vector3.ZERO
	var turning_resistance := Laws.box_inertia(Tuning.HULL_MASS, hull_size())
	# Weight of each sailor, acting where the sailor stands.
	for sailor in sailors:
		var spot: Vector3 = sailor.center_of_mass_local()
		var sailor_weight := Laws.weight_force(Tuning.SAILOR_MASS, Tuning.GRAVITY)
		force += sailor_weight
		turning += Laws.torque(basis * spot, sailor_weight)
		turning_resistance += Laws.point_mass_inertia(Tuning.SAILOR_MASS, spot)
	# Weight of the water inside the hull, lying level.
	var inside := _inside_water_forces(basis)
	force += inside["force"]
	turning += inside["torque"]
	# Outside water: buoyancy and damping on every wet hull cell.
	var water := Laws.hull_water_forces(global_transform, linear_velocity, angular_velocity,
		_cells, _cell_parts, Tuning.HULL_CELL, Tuning.WATER_LEVEL, Tuning.WATER_DENSITY,
		Tuning.GRAVITY, Tuning.WATER_DAMPING_RATE)
	force += water["force"]
	turning += water["torque"]
	displaced_water_mass = water["displaced_mass"]
	# Newton's second law needs the whole mass that has to be moved: hull, crew and inside water.
	mass = total_mass()
	inertia = turning_resistance
	apply_central_force(force)
	apply_torque(turning)


## Finds the level surface of the water inside the hull, lets anything above
## the lowest point of the rim run overboard, and returns the water's weight.
func _inside_water_forces(basis: Basis) -> Dictionary:
	if water_volume <= 0.0:
		water_center_local = Vector3.ZERO
		return {"force": Vector3.ZERO, "torque": Vector3.ZERO}
	# Flowing water lies level with the world; "frozen" water lies level with the ship.
	_surface_normal = basis.transposed() * Vector3.UP if water_can_flow else Vector3.UP
	var arms := PackedVector3Array()
	var heights := PackedFloat32Array()
	arms.resize(_inner_cells.size())
	heights.resize(_inner_cells.size())
	for i in _inner_cells.size():
		arms[i] = basis * _inner_cells[i]
		heights[i] = _surface_normal.dot(_inner_cells[i])
	var cell_height: float = Tuning.HULL_CELL.y
	_surface_height = Laws.liquid_level(water_volume, heights, _inner_parts, cell_height,
		_cell_volume(), _surface_height)
	var rim := INF
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			rim = minf(rim, _surface_normal.dot(Vector3(side * HullShape.inner_half_beam(),
				HullShape.top_y(), end * HullShape.inner_half_length())))
	if _surface_height > rim:
		_surface_height = rim
		water_volume = Laws.liquid_volume_and_surface(rim, heights, _inner_parts, cell_height,
			_cell_volume()).x
	var result := Laws.liquid_weight_forces(_surface_height, arms, heights, _inner_parts,
		cell_height, _cell_volume(), Tuning.WATER_DENSITY, Tuning.GRAVITY)
	water_center_local = basis.transposed() * result["center"]
	return result


## The outline of the inside water surface, as points in the ship's own
## directions. Empty when the hull is dry. (Geometry: where the level surface
## cuts the inside of the hull.)
func water_surface_outline() -> PackedVector3Array:
	var points := PackedVector3Array()
	if water_volume <= 0.0:
		return points
	var section := HullShape.inner_section_points()
	var half_length := HullShape.inner_half_length()
	var count := section.size()
	for i in count:
		var here := section[i]
		var next := section[(i + 1) % count]   # the last one closes the shape along the top
		# The line along the hull through this point of the cross-section...
		_add_crossing(points, Vector3(here.x, here.y, -half_length), Vector3(here.x, here.y, half_length))
		# ...and the edges of the cross-section at the bow end and the stern end.
		for end in [-half_length, half_length]:
			_add_crossing(points, Vector3(here.x, here.y, end), Vector3(next.x, next.y, end))
	if points.size() < 3:
		return PackedVector3Array()
	var middle := Vector3.ZERO
	for point in points:
		middle += point
	middle /= points.size()
	# Put the points in order around the middle so they form one outline.
	var across := _surface_normal.cross(Vector3.FORWARD).normalized()
	var along := across.cross(_surface_normal)
	var list := Array(points)
	list.sort_custom(func(p: Vector3, q: Vector3) -> bool:
		return atan2((p - middle).dot(along), (p - middle).dot(across)) \
			< atan2((q - middle).dot(along), (q - middle).dot(across)))
	return PackedVector3Array(list)


## If the water surface crosses the line from a to b, adds the crossing point.
func _add_crossing(points: PackedVector3Array, a: Vector3, b: Vector3) -> void:
	var da := _surface_normal.dot(a) - _surface_height
	var db := _surface_normal.dot(b) - _surface_height
	if da * db < 0.0:
		points.append(a.lerp(b, da / (da - db)))


func _process(_delta: float) -> void:
	_surface_mesh.clear_surfaces()
	var outline := water_surface_outline()
	if outline.size() < 3:
		return
	_surface_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, outline.size() - 1):
		_surface_mesh.surface_add_vertex(outline[0])
		_surface_mesh.surface_add_vertex(outline[i])
		_surface_mesh.surface_add_vertex(outline[i + 1])
	_surface_mesh.surface_end()


## Heel in degrees. Positive = starboard (right) side down, negative = port (left) side down.
func heel_degrees() -> float:
	return rad_to_deg(asin(clampf(-global_transform.basis.x.y, -1.0, 1.0)))


## Pitch in degrees. Positive = bow down.
func pitch_degrees() -> float:
	return rad_to_deg(asin(clampf(global_transform.basis.z.y, -1.0, 1.0)))


## True when the ship has rolled past lying on its side.
func is_capsized() -> bool:
	return global_transform.basis.y.y <= 0.0


## Depth of the middle of the keel below the water surface, in metres.
func draft() -> float:
	return Tuning.WATER_LEVEL - (global_transform * Vector3(0.0, HullShape.keel_y(), 0.0)).y


## Height of the lowest point of the hull's top edge above the outside water, in metres.
func freeboard() -> float:
	var lowest := INF
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			lowest = minf(lowest, (global_transform * Vector3(side * HullShape.half_beam(),
				HullShape.top_y(), end * Tuning.HULL_LENGTH * 0.5)).y)
	return lowest - Tuning.WATER_LEVEL


## Grey-box model: the rounded hull skin plus a flat plate at the bow and stern.
func _build_hull_model() -> void:
	var section := HullShape.outer_section_points()
	var half_length: float = Tuning.HULL_LENGTH * 0.5
	var top := HullShape.top_y()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in section.size() - 1:
		var a := section[i]
		var b := section[i + 1]
		_add_quad(tool, Vector3(a.x, a.y, -half_length), Vector3(b.x, b.y, -half_length),
			Vector3(b.x, b.y, half_length), Vector3(a.x, a.y, half_length))
		for end in [-half_length, half_length]:
			_add_quad(tool, Vector3(a.x, a.y, end), Vector3(b.x, b.y, end),
				Vector3(b.x, top, end), Vector3(a.x, top, end))
	tool.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	var material := StandardMaterial3D.new()
	material.albedo_color = Tuning.HULL_COLOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	add_child(instance)


## Looks only: an invisible lid over the open top of the hull. It stops the
## sea surface from being drawn inside the ship, where the hull keeps it out.
func _build_sea_mask() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := HullShape.half_beam()
	var z: float = Tuning.HULL_LENGTH * 0.5
	var y := HullShape.top_y()
	_add_quad(tool, Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z))
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_always;\nvoid fragment() { ALPHA = 0.0; }\n"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -1   # drawn just before the sea
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	add_child(instance)


func _add_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a, b, c, a, c, d]:
		tool.add_vertex(point)


func _build_water_surface_model() -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = _surface_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Tuning.INNER_WATER_COLOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	add_child(instance)
