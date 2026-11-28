extends MeshInstance3D
## Looks only: draws the water that lies in the bottom of the ship.
##
## The physics (ship.gd) says how much water there is and how its surface
## lies: level from side to side, following the ship lengthways. This file
## only draws that surface, as a fine net of points instead of one flat
## sheet, so that:
##   - the water ends exactly where its surface meets the curved floor, in a
##     shoreline that moves as the water runs from side to side (each row of
##     points across the ship is spread over just the wet part of that row);
##   - shallow water is clear and shows the planks and ribs through it,
##     deeper water is darker and greener, and there is a pale rim of foam
##     along the shoreline;
##   - small ripples run over it and catch the light. They follow the same
##     law as the waves outside (linear wave theory), grow with the storm,
##     and are decoration only: they push on nothing.
## It uses a plain standard material (no special drawing effect), so it
## shows on any computer.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Laws = preload("res://scripts/physics_laws.gd")

var _ship
var _across := 0          # number of points across the ship in each row
var _along := 0           # number of rows along the ship
var _half_beam := 0.0
var _zs := PackedFloat32Array()
var _indices := PackedInt32Array()
var _clock := 0.0


func setup(ship) -> void:
	_ship = ship
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_half_beam = HullShape.inner_half_beam()
	var half_length := HullShape.inner_half_length()
	_across = maxi(2, ceili(2.0 * _half_beam / Tuning.INNER_WATER_GRID.x) + 1)
	_along = maxi(2, ceili(2.0 * half_length / Tuning.INNER_WATER_GRID.y) + 1)
	for j in _along:
		_zs.append(lerpf(-half_length, half_length, float(j) / (_along - 1)))
	for j in _along - 1:
		for i in _across - 1:
			var a := j * _across + i
			_indices.append_array([a, a + 1, a + _across, a + 1, a + _across + 1, a + _across])
	mesh = ArrayMesh.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = Tuning.INNER_WATER_ROUGHNESS
	material.metallic_specular = 0.8
	material.render_priority = -2   # drawn before the invisible lid over the hull and the sea
	material_override = material


## Height of the ripples at a spot in the ship at this moment (metres), and
## how steep they are there (rise per metre across, rise per metre along).
## Two small trains of waves, each moving as linear wave theory says.
func ripple(x: float, z: float, height: float) -> Vector3:
	var total := Vector3.ZERO
	for train in Tuning.INNER_WATER_RIPPLES:
		var wavelength: float = train[0]
		var way: Vector2 = Vector2(train[1], train[2]).normalized()
		var k := TAU / wavelength
		var phase := Laws.wave_angular_speed(wavelength, Tuning.GRAVITY) * _clock
		var distance := way.x * x + way.y * z
		total.x += Laws.wave_height(height, wavelength, distance, phase)
		# The slope of a * cos(k d - phase) is -a k sin(k d - phase) along the wave.
		var slope := -height * k * sin(k * distance - phase)
		total.y += slope * way.x
		total.z += slope * way.y
	return total


func _process(delta: float) -> void:
	_clock += delta
	var arrays_mesh: ArrayMesh = mesh
	arrays_mesh.clear_surfaces()
	if _ship == null or _ship.water_volume <= 0.0:
		return
	var plane: Plane = _ship.inside_water_plane()
	var normal: Vector3 = plane.normal
	if absf(normal.y) < 0.05:
		return   # the ship lies on its side: nothing sensible to draw
	var storm: float = clampf(_ship.sea.amplitude / Tuning.INNER_WATER_RIPPLE_FULL_AT, 0.0, 1.0)
	var height: float = lerpf(Tuning.INNER_WATER_RIPPLE_CALM, Tuning.INNER_WATER_RIPPLE_STORM, storm)
	var count := _across * _along
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	points.resize(count)
	normals.resize(count)
	colors.resize(count)
	var any_wet := false
	for j in _along:
		var z := _zs[j]
		# The level surface at height a + b * x in this row, over the floor.
		var a := (plane.d - normal.z * z) / normal.y
		var b := -normal.x / normal.y
		var wet := wet_span(a, b, _half_beam)
		any_wet = any_wet or wet.y > wet.x
		for i in _across:
			var x := lerpf(wet.x, wet.y, float(i) / (_across - 1))
			var index := j * _across + i
			var level := a + b * x
			var depth := maxf(level - HullShape.inner_bottom_y(x), 0.0)
			# Ripples fade out at the shoreline, where the water is too thin to move.
			var waves := ripple(x, z, height * clampf(depth / Tuning.INNER_WATER_FOAM_DEPTH, 0.0, 1.0))
			points[index] = Vector3(x, level + waves.x, z)
			normals[index] = Vector3(-waves.y, 1.0, -waves.z).normalized()
			colors[index] = water_color(depth)
	if not any_wet:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	arrays_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Geometry: the part of one row across the ship that is under water, as
## (from x, to x). The water surface in the row lies at height a + b * x;
## the floor is the hull's rounded inside. Because the floor curves up and
## the surface is straight, the wet part is one piece: found by first
## looking for the deepest spot, then for the two shorelines either side of
## it (halving the search each time). Returns (0, 0) for a dry row.
static func wet_span(a: float, b: float, half_beam: float) -> Vector2:
	var depth := func(x: float) -> float: return a + b * x - HullShape.inner_bottom_y(x)
	var low := -half_beam
	var high := half_beam
	for step in 25:
		var left := lerpf(low, high, 0.382)
		var right := lerpf(low, high, 0.618)
		if depth.call(left) < depth.call(right):
			low = left
		else:
			high = right
	var deepest := (low + high) * 0.5
	if depth.call(deepest) <= 0.0:
		return Vector2.ZERO
	var ends := Vector2(-half_beam, half_beam)
	for side in [0, 1]:
		var wall: float = ends[side]
		if depth.call(wall) > 0.0:
			continue   # the water reaches the hull side
		var wet_x := deepest
		var dry_x := wall
		for step in 20:
			var middle := (wet_x + dry_x) * 0.5
			if depth.call(middle) > 0.0:
				wet_x = middle
			else:
				dry_x = middle
		ends[side] = (wet_x + dry_x) * 0.5
	return ends


## The colour of the water where it is this deep (metres): a pale foamy rim
## at the shoreline, then clear shallow water, getting darker and more
## solid the deeper it is.
static func water_color(depth: float) -> Color:
	var deep := clampf(depth / Tuning.INNER_WATER_DEEP_AT, 0.0, 1.0)
	var color: Color = Tuning.INNER_WATER_SHALLOW_COLOR.lerp(Tuning.INNER_WATER_DEEP_COLOR, deep)
	var foam := 1.0 - clampf(depth / Tuning.INNER_WATER_FOAM_DEPTH, 0.0, 1.0)
	return color.lerp(Tuning.INNER_WATER_FOAM_COLOR, foam * foam)
