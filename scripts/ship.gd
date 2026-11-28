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
## Leaks let water in through holes in the hull (Torricelli's law). Where the
## sea stands higher than the hull's edge, water pours in over it (weir
## equation). Waves turn the ship sideways (Munk moment) unless a sailor
## pushes the steering oar the other way.
## Floating, heeling and righting follow from these; there is no separate
## stability formula.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Leak = preload("res://scripts/leak.gd")
const Sea = preload("res://scripts/sea.gd")
const Models = preload("res://scripts/models.gd")
const InsideWaterView = preload("res://scripts/inside_water_view.gd")

var sailors: Array = []
## The open leaks.
var leaks: Array = []
## Water coming in through all leaks together right now, in m^3 per second.
var leak_inflow := 0.0
## Water coming in over the hull's edge right now, in m^3 per second (negative = pouring out).
var rim_inflow := 0.0
## The sea the ship floats on.
var sea := Sea.new()
## Heavy things lying in the ship (the barrel, Jesus). Each presses down where it lies.
var cargo: Array = []
## Steering oar: -1 = pushed fully to turn the bow left, +1 = fully right, 0 = nobody steering.
var steer_input := 0.0
## How much of the sail is out: 0 = all taken in, 1 = fully out and catching the wind.
var sail_out := 0.0
## Wind speed in m/s. The wind blows the way the waves travel.
var wind_speed := 0.0
var _rim_points: PackedVector3Array    # points along the hull's top edge
var _rim_lengths: PackedFloat32Array   # how many metres of edge each point stands for
var _hull_volume := 0.0                # m^3 of the whole hull, the most water it can push aside
var _recent_edge_margin := INF         # the closest the edge came to the water lately
var _edge_memory: Array = []           # edge margins of the last few seconds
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
var _sail_pivot: Node3D                # looks: the sail hangs from here
var _sail_sway := 0.0                  # looks: the clock that makes the sail swing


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
	var high := Vector3(HullShape.half_beam(), HullShape.top_y_at(Tuning.HULL_LENGTH * 0.5),
		Tuning.HULL_LENGTH * 0.5)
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
	for part in _cell_parts:
		_hull_volume += part * _cell_volume()
	_build_rim_points()
	_build_hull_model()
	_build_water_surface_model()
	_build_sea_mask()
	set_crew(Tuning.SAILOR_COUNT)


## Sets how many sailors are in the ship (1 to 4) and lines them up along the
## middle. A smaller crew weighs less, so the ship floats higher: that follows
## by itself from Archimedes, nothing is adjusted for it. Meant for before
## the storm starts.
func set_crew(count: int) -> void:
	while sailors.size() > count:
		var gone = sailors.pop_back()
		remove_child(gone)
		gone.queue_free()
	while sailors.size() < count:
		var sailor := Sailor.new()
		sailor.setup(sailors.size())
		add_child(sailor)
		sailors.append(sailor)
	var first := -(count - 1) * 0.5 * Tuning.SAILOR_START_SPACING
	for i in count:
		sailors[i].place(Vector2(0.0, first + i * Tuning.SAILOR_START_SPACING))
	if not is_inside_tree():
		# Start at the depth where the ship floats in balance, so it does not bob at the start.
		position = Vector3(position.x, Tuning.WATER_LEVEL - HullShape.keel_y() - expected_draft(0.0, count),
			position.z)


## The box the hull fits in, as (beam, depth, length): x = sideways, y = up, z = lengthways.
static func hull_size() -> Vector3:
	return Vector3(Tuning.HULL_BEAM, Tuning.HULL_DEPTH, Tuning.HULL_LENGTH)


static func _cell_volume() -> float:
	return Tuning.HULL_CELL.x * Tuning.HULL_CELL.y * Tuning.HULL_CELL.z


## How much water fits inside the hull, filled to the brim, in cubic metres.
func water_capacity() -> float:
	return _capacity


## Mass of hull and crew, without any water inside.
static func dry_mass(crew: int = Tuning.SAILOR_COUNT) -> float:
	return Tuning.HULL_MASS + crew * Tuning.SAILOR_MASS


func water_mass() -> float:
	return Laws.displaced_mass(water_volume, Tuning.WATER_DENSITY)


## Mass of everything heavy lying in the ship (barrel, Jesus).
func cargo_mass() -> float:
	var total := 0.0
	for thing in cargo:
		total += thing.mass
	return total


## Mass of hull, crew, cargo and the water inside.
func total_mass() -> float:
	var overboard := 0
	for sailor in sailors:
		if not sailor.is_aboard():
			overboard += 1
	return dry_mass(sailors.size()) - overboard * Tuning.SAILOR_MASS + cargo_mass() + water_mass()


## Puts something heavy in the ship. From then on the ship feels its weight.
func add_cargo(thing) -> void:
	add_child(thing)
	cargo.append(thing)


## Law: Archimedes' principle. The ship sinks when its total mass is more
## than the mass of water the whole hull can push aside. This is the amount
## of water inside (m^3) at which that happens.
func sink_volume() -> float:
	return (Laws.displaced_mass(_hull_volume, Tuning.WATER_DENSITY) - dry_mass(sailors.size()) - cargo_mass()) \
		/ Tuning.WATER_DENSITY


## The water gauge: 0 = dry ship, 1 = so much water inside that the ship sinks.
func water_danger() -> float:
	return clampf(water_volume / sink_volume(), 0.0, 1.0)


## How far the lowest point of the hull's edge is above the sea at that
## place right now, waves included, in metres. Negative = the sea is coming in.
func edge_margin() -> float:
	var lowest := INF
	for point in _rim_points:
		var world := global_transform * point
		lowest = minf(lowest, world.y - sea.height_at(world.x, world.z))
	return lowest


## The point of the hull's edge that is closest to the waves right now, in the ship's own directions.
func lowest_edge_point() -> Vector3:
	var lowest := INF
	var where := Vector3.ZERO
	for point in _rim_points:
		var world := global_transform * point
		var margin := world.y - sea.height_at(world.x, world.z)
		if margin < lowest:
			lowest = margin
			where = point
	return where


## The edge gauge: 0 = the edge stayed well clear of the waves lately,
## 1 = the edge went well under the water.
func edge_danger() -> float:
	return clampf((Tuning.EDGE_SAFE_MARGIN - _recent_edge_margin)
		/ (Tuning.EDGE_SAFE_MARGIN - Tuning.EDGE_LOST_MARGIN), 0.0, 1.0)


## The danger level that drives all warnings: the worse of the two gauges.
func danger() -> float:
	return maxf(water_danger(), edge_danger())


## Depth of the inside water at a spot in the ship, in metres (0 = dry there).
func water_depth_at(spot: Vector2) -> float:
	if water_volume <= 0.0:
		return 0.0
	var floor_point := Vector3(spot.x, HullShape.inner_bottom_y(spot.x), spot.y)
	return maxf(0.0, _surface_height - _surface_normal.dot(floor_point))


## The spot on the centre line or sides where the inside water is deepest
## right now (the low side), among a few candidate spots.
func deepest_water_spot() -> Vector2:
	var best := Vector2.ZERO
	var best_depth := -1.0
	var limit := Sailor.walk_limit()
	for x in [-limit.x, -limit.x * 0.5, 0.0, limit.x * 0.5, limit.x]:
		for z in [-limit.y * 0.7, 0.0, limit.y * 0.7]:
			var depth := water_depth_at(Vector2(x, z))
			if depth > best_depth:
				best_depth = depth
				best = Vector2(x, z)
	return best


## One scoop with a bucket at a spot in the ship. Takes out more water where
## it is deeper, up to a full bucket. Returns the amount taken out (m^3).
func bail(spot: Vector2) -> float:
	var scoop := minf(water_volume, Laws.scoop_volume(water_depth_at(spot),
		Tuning.BUCKET_OPENING_AREA, Tuning.BUCKET_VOLUME))
	add_water(-scoop)
	return scoop


## Height of the sea surface at a point given in the ship's own directions.
func sea_height_at_local(point: Vector3) -> float:
	var world := global_transform * point
	return sea.height_at(world.x, world.z)


## How far the bow points away from "straight into the waves", in radians.
## 0 = bow into the waves, a quarter turn = sideways to them.
func heading_error() -> float:
	var bow := -global_transform.basis.z
	var into: Vector2 = -sea.direction
	return atan2(into.y * bow.x - into.x * bow.z, into.x * bow.x + into.y * bow.z)


## True when the ship is lost: rolled over, or its top edge is well under the sea.
func is_sunk() -> bool:
	var top := global_transform * Vector3(0.0, HullShape.top_y(), 0.0)
	return is_capsized() or top.y < sea.height_at(top.x, top.z) - Tuning.SUNK_DEPTH


## Draft (depth of the keel under water) that Archimedes predicts for the
## level ship with a given amount of water inside.
static func expected_draft(inside_water_mass := 0.0, crew: int = Tuning.SAILOR_COUNT) -> float:
	return HullShape.draft_for_mass(dry_mass(crew) + inside_water_mass)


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
## Several sailors on one leak patch it faster. Patched leaks disappear.
## Returns, for every leak patched this step, the list of sailors who did it.
func patch_leaks(holding: Array, delta: float) -> Array:
	var patched := []
	for leak in leaks.duplicate():
		var workers := []
		for i in sailors.size():
			if holding[i] and sailors[i].deck_position.distance_to(leak.deck_position) \
					<= Tuning.LEAK_PATCH_REACH:
				workers.append(i)
		if leak.patch_step(workers.size(), delta):
			leaks.erase(leak)
			leak.queue_free()
			patched.append(workers)
	return patched


## Water coming in through one leak right now, in m^3 per second (Torricelli).
func leak_flow(leak) -> float:
	var hole_height: float = (global_transform * leak.position).y
	var inside_level := _inside_level_at(leak.position)
	return Laws.hole_inflow(Leak.hole_area(), Tuning.LEAK_DISCHARGE_COEFFICIENT,
		sea_height_at_local(leak.position), inside_level, hole_height, Tuning.GRAVITY)


## Height in the world of the inside water surface straight above or below a
## point of the ship (minus infinity when the ship is dry).
func _inside_level_at(point: Vector3) -> float:
	if water_volume <= 0.0:
		return -INF
	return (global_transform * point).y + _surface_height - _surface_normal.dot(point)


## The head that drives a leak: how far the sea stands above the hole, or
## above the inside water when that covers the hole. In metres.
func leak_head(leak) -> float:
	var hole_height: float = (global_transform * leak.position).y
	return sea_height_at_local(leak.position) - maxf(hole_height, _inside_level_at(leak.position))


## The wind's push on the sail right now, in newton, as a force in the world.
func sail_force() -> Vector3:
	var push := Laws.wind_force(Tuning.AIR_DENSITY, Tuning.SAIL_DRAG, Tuning.SAIL_AREA * sail_out, wind_speed)
	return Vector3(sea.direction.x, 0.0, sea.direction.y) * push


## The point on the mast where the wind's push on the sail acts, in the ship's own directions.
func sail_center_local() -> Vector3:
	return Vector3(Tuning.MAST_SPOT.x, HullShape.inner_bottom_y(Tuning.MAST_SPOT.x) + Tuning.SAIL_CENTER_HEIGHT,
		Tuning.MAST_SPOT.y)


## Sailors haul on the sail for a time step: `hands` sailors take it in that much faster.
func furl_sail(hands: int, delta: float) -> void:
	sail_out = maxf(sail_out - hands * delta / Tuning.SAIL_FURL_SECONDS, 0.0)


## Gravity as felt on the ship's floor: x and y = the pull along the floor
## (to starboard, to the stern), z = the pull pressing onto the floor.
func floor_gravity() -> Vector3:
	var local := global_transform.basis.transposed() * Vector3(0.0, -Tuning.GRAVITY, 0.0)
	return Vector3(local.x, local.z, -local.y)


## Water pouring over the hull's top edge right now, in m^3 per second.
## Positive = the sea comes in, negative = inside water pours out. The weir
## equation is applied in both directions at every point along the edge.
func rim_flow() -> float:
	var total := 0.0
	for i in _rim_points.size():
		var world := global_transform * _rim_points[i]
		var coming_in := Laws.weir_flow_per_metre(sea.height_at(world.x, world.z) - world.y,
			Tuning.RIM_FLOW_COEFFICIENT, Tuning.GRAVITY)
		var going_out := Laws.weir_flow_per_metre(_inside_level_at(_rim_points[i]) - world.y,
			Tuning.RIM_FLOW_COEFFICIENT, Tuning.GRAVITY)
		total += (coming_in - going_out) * _rim_lengths[i]
	return total


## Points along the top edge of the hull, each standing for a piece of edge.
func _build_rim_points() -> void:
	var half_beam := HullShape.inner_half_beam()
	var half_length := HullShape.inner_half_length()
	var along := maxi(1, roundi(2.0 * half_length / Tuning.RIM_SAMPLE_SPACING))
	var across := maxi(1, roundi(2.0 * half_beam / Tuning.RIM_SAMPLE_SPACING))
	for i in along:
		var z := lerpf(-half_length, half_length, (i + 0.5) / along)
		for side in [-1.0, 1.0]:
			_rim_points.append(Vector3(side * half_beam, HullShape.top_y_at(z), z))
			_rim_lengths.append(2.0 * half_length / along)
	for i in across:
		var x := lerpf(-half_beam, half_beam, (i + 0.5) / across)
		for end in [-1.0, 1.0]:
			_rim_points.append(Vector3(x, HullShape.top_y_at(half_length), end * half_length))
			_rim_lengths.append(2.0 * half_beam / across)


func _physics_process(delta: float) -> void:
	# Leaks: water runs in through every hole that lies below the sea surface.
	leak_inflow = 0.0
	for leak in leaks:
		leak_inflow += leak_flow(leak)
		leak.show_jet(Laws.jet_height(leak_head(leak)))
	add_water(leak_inflow * delta)
	# Water pouring over the hull's edge, in or out.
	sea.advance(delta)
	rim_inflow = rim_flow()
	add_water(rim_inflow * delta)
	# Remember how close the edge came to the water in the last few seconds.
	_edge_memory.append(edge_margin())
	if _edge_memory.size() > int(Tuning.EDGE_MEMORY_SECONDS / delta):
		_edge_memory.pop_front()
	_recent_edge_margin = _edge_memory.min()
	var basis := global_transform.basis
	# Weight of the hull, acting at the hull's centre of mass.
	var force := Laws.weight_force(Tuning.HULL_MASS, Tuning.GRAVITY)
	var turning := Vector3.ZERO
	var turning_resistance := Laws.box_inertia(Tuning.HULL_MASS, hull_size())
	# Weight of each sailor, acting where the sailor stands.
	for sailor in sailors:
		if not sailor.is_aboard():
			continue   # a sailor in the water does not weigh on the ship
		var spot: Vector3 = sailor.center_of_mass_local()
		var sailor_weight := Laws.weight_force(Tuning.SAILOR_MASS, Tuning.GRAVITY)
		force += sailor_weight
		turning += Laws.torque(basis * spot, sailor_weight)
		turning_resistance += Laws.point_mass_inertia(Tuning.SAILOR_MASS, spot)
	# Weight of the barrel and of Jesus, acting where they lie.
	for thing in cargo:
		var spot: Vector3 = thing.center_of_mass_local()
		var thing_weight := Laws.weight_force(thing.mass, Tuning.GRAVITY)
		force += thing_weight
		turning += Laws.torque(basis * spot, thing_weight)
		turning_resistance += Laws.point_mass_inertia(thing.mass, spot)
	# Weight of the water inside the hull, lying level.
	var inside := _inside_water_forces(basis)
	force += inside["force"]
	turning += inside["torque"]
	# Outside water: buoyancy and damping on every wet hull cell.
	var water := Laws.hull_water_forces(global_transform, linear_velocity, angular_velocity,
		_cells, _cell_parts, Tuning.HULL_CELL, Tuning.WATER_LEVEL, Tuning.WATER_DENSITY,
		Tuning.GRAVITY, Tuning.WATER_DAMPING_RATE, sea.amplitude, Tuning.WAVE_LENGTH,
		sea.direction, sea.phase)
	force += water["force"]
	turning += water["torque"]
	displaced_water_mass = water["displaced_mass"]
	# The wind's push on whatever sail is out, acting high up on the mast: it
	# leans the ship over, turns it, and drives it downwind (drag equation).
	var sail_push := sail_force()
	force += sail_push
	turning += Laws.torque(basis * sail_center_local(), sail_push)
	# Waves turn a long hull sideways to them (Munk moment)...
	turning.y += Laws.munk_moment(Tuning.WATER_DENSITY,
		Laws.wave_mean_speed_squared(sea.amplitude, Tuning.WAVE_LENGTH, Tuning.GRAVITY),
		displaced_water_mass / Tuning.WATER_DENSITY, Tuning.TURNING_FACTOR, heading_error())
	# ...and a sailor on the steering oar pushes back: torque = force times half the ship's length.
	turning.y -= clampf(steer_input, -1.0, 1.0) * Tuning.STEERING_FORCE * Tuning.HULL_LENGTH * 0.5
	# Newton's second law needs the whole mass that has to be moved: hull, crew and inside water.
	mass = total_mass()
	inertia = turning_resistance
	apply_central_force(force)
	apply_torque(turning)


## Finds the level surface of the water inside the hull and returns the water's weight.
func _inside_water_forces(basis: Basis) -> Dictionary:
	if water_volume <= 0.0:
		water_center_local = Vector3.ZERO
		return {"force": Vector3.ZERO, "torque": Vector3.ZERO}
	# Flowing water lies level from side to side. The ribs across the hull bottom
	# stop it from running along the ship, so lengthways it follows the ship.
	# "Frozen" water (tests only) lies level with the ship in both directions.
	_surface_normal = Vector3.UP
	if water_can_flow:
		var up := basis.transposed() * Vector3.UP
		_surface_normal = Vector3(up.x, up.y, 0.0).normalized()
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
	# The sail is drawn as far out as the physics says it is, and swings and
	# flaps harder the stronger the wind.
	var blow := clampf(wind_speed / 25.0, 0.0, 1.0)
	_sail_sway += _delta * (2.0 + 9.0 * blow)
	_sail_pivot.visible = sail_out > 0.01
	_sail_pivot.scale = Vector3(1.0, maxf(sail_out, 0.01), 1.0 + 0.5 * blow + 0.25 * blow * sin(_sail_sway * 1.7))
	_sail_pivot.rotation.x = (0.06 + 0.2 * blow) * sin(_sail_sway)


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
	for point in _rim_points:
		lowest = minf(lowest, (global_transform * point).y)
	return lowest - Tuning.WATER_LEVEL


## Grey-box model: the rounded hull skin plus a flat plate at the bow and stern.
func _build_hull_model() -> void:
	var section := HullShape.outer_section_points()
	var half_length: float = Tuning.HULL_LENGTH * 0.5
	var half_beam := HullShape.half_beam()
	var top := HullShape.top_y()
	var end_top := HullShape.top_y_at(half_length)
	var slices := 14
	# The skin, drawn as planks in two alternating shades.
	var planks := [SurfaceTool.new(), SurfaceTool.new()]
	var dark := SurfaceTool.new()
	for tool in planks + [dark]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in section.size() - 1:
		var a := section[i]
		var b := section[i + 1]
		_add_quad(planks[i % 2], Vector3(a.x, a.y, -half_length), Vector3(b.x, b.y, -half_length),
			Vector3(b.x, b.y, half_length), Vector3(a.x, a.y, half_length))
		for end in [-1.0, 1.0]:
			# Looks only: beyond each flat end of the hull the planks run together into a
			# pointed prow, as on boats of the time. These points push no water aside in the physics.
			var tip_z: float = end * (half_length + Tuning.PROW_LENGTH)
			var tip_a := Vector3(0.0, lerpf(a.y, end_top + 0.15, 0.55), tip_z)
			var tip_b := Vector3(0.0, lerpf(b.y, end_top + 0.15, 0.55), tip_z)
			_add_quad(planks[i % 2], Vector3(a.x, a.y, end * half_length), Vector3(b.x, b.y, end * half_length), tip_b, tip_a)
	# The top strake: the sides rise towards bow and stern (the sheer).
	for j in slices:
		var z0 := lerpf(-half_length, half_length, float(j) / slices)
		var z1 := lerpf(-half_length, half_length, float(j + 1) / slices)
		for side in [-1.0, 1.0]:
			var x: float = side * half_beam
			_add_quad(planks[1], Vector3(x, top, z0), Vector3(x, top, z1),
				Vector3(x, HullShape.top_y_at(z1), z1), Vector3(x, HullShape.top_y_at(z0), z0))
			# A dark rail along the edge.
			_add_quad(dark, Vector3(x - 0.07, HullShape.top_y_at(z0) + 0.02, z0), Vector3(x + 0.07, HullShape.top_y_at(z0) + 0.02, z0),
				Vector3(x + 0.07, HullShape.top_y_at(z1) + 0.02, z1), Vector3(x - 0.07, HullShape.top_y_at(z1) + 0.02, z1))
	for end in [-1.0, 1.0]:
		var z: float = end * half_length
		var tip := Vector3(0.0, end_top + 0.15, end * (half_length + Tuning.PROW_LENGTH))
		# The raised sides at the ends, a small deck over each prow, and a tall post at the tip.
		_add_quad(planks[1], Vector3(-half_beam, top, z), Vector3(half_beam, top, z),
			Vector3(half_beam, end_top, z), Vector3(-half_beam, end_top, z))
		for side in [-1.0, 1.0]:
			_add_quad(planks[1], Vector3(side * half_beam, top, z), Vector3(side * half_beam, end_top, z),
				tip, Vector3(0.0, lerpf(top, end_top + 0.15, 0.55), tip.z))
		_add_quad(dark, Vector3(-half_beam, end_top, z), Vector3(half_beam, end_top, z), tip, tip)
		Models.rod(self, tip + Vector3(0.0, -0.9, 0.0), tip + Vector3(0.0, Tuning.STEM_POST_HEIGHT, end * 0.25),
			0.07, Tuning.WOOD_DARK_COLOR)
	var shades := [Tuning.WOOD_COLOR, Tuning.WOOD_LIGHT_COLOR]
	for i in 2:
		planks[i].generate_normals()
		_add_mesh(planks[i].commit(), shades[i])
	# Ribs across the inside of the hull bottom (the ones that keep the water from running along the ship).
	var inner := HullShape.inner_section_points()
	var rib_z := -HullShape.inner_half_length() + Tuning.RIB_SPACING * 0.5
	while rib_z < HullShape.inner_half_length():
		for i in inner.size() - 1:
			var a := inner[i] + Vector2(0.0, 0.015)
			var b := inner[i + 1] + Vector2(0.0, 0.015)
			_add_quad(dark, Vector3(a.x, a.y, rib_z - 0.04), Vector3(b.x, b.y, rib_z - 0.04),
				Vector3(b.x, b.y, rib_z + 0.04), Vector3(a.x, a.y, rib_z + 0.04))
		rib_z += Tuning.RIB_SPACING
	dark.generate_normals()
	_add_mesh(dark.commit(), Tuning.WOOD_DARK_COLOR)
	# The mast with its furled sail, ropes to bow, stern and both sides, and an oil lamp.
	# It weighs nothing in the physics, but it is solid: nobody walks through it.
	var foot := Vector3(Tuning.MAST_SPOT.x, HullShape.inner_bottom_y(Tuning.MAST_SPOT.x), Tuning.MAST_SPOT.y)
	var stays := []
	for end in [-1.0, 1.0]:
		stays.append(Vector3(0.0, end_top + 0.15, end * (half_length + Tuning.PROW_LENGTH)) - foot)
		stays.append(Vector3(end * half_beam, HullShape.top_y_at(foot.z + 0.6), foot.z + 0.6) - foot)
	var mast := Models.mast(Tuning.MAST_HEIGHT, stays)
	mast.position = foot
	add_child(mast)
	# The sail itself, hanging from the yard. It is drawn as far out as the physics says it is.
	_sail_pivot = Node3D.new()
	_sail_pivot.position = foot + Vector3(0.0, Tuning.MAST_HEIGHT * 0.84 - 0.1, 0.08)
	add_child(_sail_pivot)
	# The cloth is an ordinary shape made of flat panels, bellied out by the wind
	# and with a darker seam between the panels. Nothing fancy: it must show on
	# every graphics card.
	var sail_height: float = Tuning.SAIL_AREA / Tuning.SAIL_WIDTH
	var panels := 8
	var rows := 6
	var cloth := [SurfaceTool.new(), SurfaceTool.new()]
	for tool in cloth:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for column in panels:
		for row in rows:
			var corners := []
			for corner in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var across: float = float(column + corner[0]) / panels
				var down: float = float(row + corner[1]) / rows
				# Belly: deepest in the middle of the sail, none along the yard.
				var belly: float = sin(across * PI) * sin(down * PI * 0.5) * Tuning.SAIL_BELLY
				corners.append(Vector3((across - 0.5) * Tuning.SAIL_WIDTH, -down * sail_height, belly))
			_add_quad(cloth[column % 2], corners[0], corners[1], corners[2], corners[3])
	var cloth_shades := [Tuning.SAIL_COLOR, Tuning.SAIL_COLOR.darkened(0.12)]
	for i in 2:
		cloth[i].generate_normals()
		var panel := MeshInstance3D.new()
		panel.mesh = cloth[i].commit()
		var cloth_material := StandardMaterial3D.new()
		cloth_material.albedo_color = cloth_shades[i]
		cloth_material.roughness = 0.95
		cloth_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		panel.material_override = cloth_material
		_sail_pivot.add_child(panel)
	# Fishing gear stowed along the sides, out of the way of the sailors' feet.
	var gear_x := half_beam - 0.2
	var gear := [[Models.net_heap(), Vector3(-gear_x, 0.0, 1.2)], [Models.fish_basket(), Vector3(gear_x, 0.0, -0.2)],
		[Models.rope_coil(), Vector3(-gear_x, 0.0, -1.3)], [Models.fish_basket(), Vector3(-gear_x, 0.0, 0.2)]]
	for item in gear:
		item[0].position = item[1] + Vector3(0.0, HullShape.inner_bottom_y(item[1].x), 0.0)
		add_child(item[0])
	for side_z in [[1.0, 0.4], [1.0, 0.55]]:
		var y: float = HullShape.inner_bottom_y(gear_x + 0.08) + 0.06 + (side_z[1] - 0.4)
		Models.rod(self, Vector3(gear_x + 0.05, y, 0.9), Vector3(gear_x + 0.05, y, 3.0), 0.035, Tuning.WOOD_LIGHT_COLOR)


func _add_mesh(mesh: Mesh, color: Color) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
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


## Looks only: the water lying in the bottom of the ship (see inside_water_view.gd).
func _build_water_surface_model() -> void:
	var view := InsideWaterView.new()
	view.setup(self)
	add_child(view)


## The level surface of the inside water, in the ship's own directions: the
## points p with normal . p = d. (Its height only means something while
## there is water in the ship.)
func inside_water_plane() -> Plane:
	return Plane(_surface_normal, _surface_height)
