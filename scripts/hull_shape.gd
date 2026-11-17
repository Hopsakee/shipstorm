extends RefCounted
## The shape of the hull. Pure geometry, no forces. The hull has the same
## cross-section from bow to stern: a rounded bowl. Seen from behind, the
## outside of the hull at a distance x from the centreline lies at height
##   depth * (x / half_beam) ^ roundness      above the keel.
## Roundness 2 is a parabola (a round bowl), higher numbers are boxier.
## All points here are in the ship's own directions, measured from the point
## where the empty ship's weight acts: x = to starboard, y = up, z = to the stern.

const Tuning = preload("res://scripts/tuning.gd")


static func keel_y() -> float:
	return -Tuning.HULL_COM_HEIGHT


## Height (y) of the hull's top edge in the middle of the ship, where it is lowest.
static func top_y() -> float:
	return Tuning.HULL_DEPTH - Tuning.HULL_COM_HEIGHT


## Height (y) of the hull's top edge at a place along the ship (z). The edge
## sweeps up towards bow and stern (the sheer), as on real boats: lowest in
## the middle, highest at the ends.
static func top_y_at(z: float) -> float:
	var along := z / (Tuning.HULL_LENGTH * 0.5)
	return top_y() + Tuning.HULL_SHEER * along * along


static func half_beam() -> float:
	return Tuning.HULL_BEAM * 0.5


static func inner_half_beam() -> float:
	return half_beam() - Tuning.HULL_SHELL_THICKNESS


static func inner_half_length() -> float:
	return Tuning.HULL_LENGTH * 0.5 - Tuning.HULL_SHELL_THICKNESS


## Height (y) of the outside of the hull bottom at sideways position x.
static func outer_bottom_y(x: float) -> float:
	return keel_y() + Tuning.HULL_DEPTH * pow(absf(x) / half_beam(), Tuning.HULL_ROUNDNESS)


## Height (y) of the inside of the hull bottom at sideways position x:
## the floor the sailors stand on and the water lies on.
static func inner_bottom_y(x: float) -> float:
	var inner_depth: float = Tuning.HULL_DEPTH - Tuning.HULL_SHELL_THICKNESS
	return keel_y() + Tuning.HULL_SHELL_THICKNESS \
		+ inner_depth * pow(absf(x) / inner_half_beam(), Tuning.HULL_ROUNDNESS)


## How steeply the inside floor rises sideways at position x (rise per metre).
static func inner_bottom_slope(x: float) -> float:
	var inner_depth: float = Tuning.HULL_DEPTH - Tuning.HULL_SHELL_THICKNESS
	return signf(x) * inner_depth * Tuning.HULL_ROUNDNESS / inner_half_beam() \
		* pow(absf(x) / inner_half_beam(), Tuning.HULL_ROUNDNESS - 1.0)


## Is this point part of the hull as the outside water sees it?
static func is_in_hull(point: Vector3) -> bool:
	return absf(point.x) <= half_beam() and absf(point.z) <= Tuning.HULL_LENGTH * 0.5 \
		and point.y <= top_y_at(point.z) and point.y >= outer_bottom_y(point.x)


## Is this point in the open space inside the hull, where water can collect?
static func is_in_inner_space(point: Vector3) -> bool:
	return absf(point.x) <= inner_half_beam() and absf(point.z) <= inner_half_length() \
		and point.y <= top_y_at(point.z) and point.y >= inner_bottom_y(point.x)


## Area of the hull cross-section below a given draft (depth of the keel under
## water), by integrating the width of the hull over the height.
static func section_area_below(draft: float) -> float:
	var power := 1.0 + 1.0 / Tuning.HULL_ROUNDNESS
	return 2.0 * half_beam() * pow(Tuning.HULL_DEPTH, 1.0 - power) * pow(draft, power) / power


## Law: Archimedes' principle for this hull shape, level and upright.
## The mass of water pushed aside at a given draft is density * length * area.
static func displaced_mass_at_draft(draft: float) -> float:
	return Tuning.WATER_DENSITY * Tuning.HULL_LENGTH * section_area_below(draft)


## Law: Archimedes' principle, the other way round: the draft at which the
## level ship pushes aside exactly its own mass of water.
static func draft_for_mass(mass: float) -> float:
	var power := 1.0 + 1.0 / Tuning.HULL_ROUNDNESS
	var area := mass / (Tuning.WATER_DENSITY * Tuning.HULL_LENGTH)
	return pow(area * power / (2.0 * half_beam() * pow(Tuning.HULL_DEPTH, 1.0 - power)), 1.0 / power)


## Points along the inside of the cross-section, from the port rim down
## through the keel and up to the starboard rim (x, y only).
static func inner_section_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in Tuning.HULL_MODEL_SEGMENTS + 1:
		var x := lerpf(-inner_half_beam(), inner_half_beam(), float(i) / Tuning.HULL_MODEL_SEGMENTS)
		points.append(Vector2(x, inner_bottom_y(x)))
	return points


## The same for the outside of the hull.
static func outer_section_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in Tuning.HULL_MODEL_SEGMENTS + 1:
		var x := lerpf(-half_beam(), half_beam(), float(i) / Tuning.HULL_MODEL_SEGMENTS)
		points.append(Vector2(x, outer_bottom_y(x)))
	return points
