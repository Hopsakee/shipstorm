extends RefCounted
## All physics formulas of the game. Every function names the real law it
## implements. No function here contains a number of its own: sizes and masses
## come in as arguments, and the caller takes them from tuning.gd.


## Law: Newton's law of gravity near the Earth's surface, W = m * g.
## Returns the weight force (pointing down) of a mass.
static func weight_force(mass: float, gravity: float) -> Vector3:
	return Vector3(0.0, -mass * gravity, 0.0)


## Law: Archimedes' principle, part 1. The mass of water pushed aside by a
## submerged volume is density * volume.
static func displaced_mass(submerged_volume: float, water_density: float) -> float:
	return water_density * submerged_volume


## Law: Archimedes' principle, part 2. The upward push equals the weight of
## the displaced water: F = rho * V * g.
static func buoyant_force(submerged_volume: float, water_density: float, gravity: float) -> Vector3:
	return Vector3(0.0, displaced_mass(submerged_volume, water_density) * gravity, 0.0)


## Law: Archimedes' principle applied to a floating box. A box floats at the
## draft where displaced water mass equals its own mass:
## draft = mass / (rho * length * beam).
static func box_equilibrium_draft(mass: float, water_density: float, length: float, beam: float) -> float:
	return mass / (water_density * length * beam)


## Geometry (not a force law): which part of a small cell lies under a flat
## water surface. 0 = fully dry, 1 = fully under water. The cell is treated as
## upright, which is accurate when cells are small.
static func cell_submerged_fraction(cell_center_y: float, cell_size: float, water_level: float) -> float:
	return clampf((water_level - (cell_center_y - cell_size * 0.5)) / cell_size, 0.0, 1.0)


## Law: rigid body kinematics. The velocity of a point on a turning body is
## v_point = v + omega x r.
static func point_velocity(linear_velocity: Vector3, angular_velocity: Vector3, arm: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(arm)


## Law: definition of torque (moment of a force), tau = r x F.
static func torque(arm: Vector3, force: Vector3) -> Vector3:
	return arm.cross(force)


## Law: linear (viscous) damping, F = -c * m * v, as used in linear ship motion
## theory for the braking effect of water on a moving hull. Here m is the mass
## of water the cell displaces and c is the damping rate (a tuning knob).
static func water_damping_force(damping_rate: float, cell_displaced_mass: float, velocity: Vector3) -> Vector3:
	return -damping_rate * cell_displaced_mass * velocity


## Law: moment of inertia of a solid uniform box about its centre,
## I_x = m/12 * (y^2 + z^2), and likewise for the other axes.
static func box_inertia(mass: float, size: Vector3) -> Vector3:
	return Vector3(
		mass / 12.0 * (size.y * size.y + size.z * size.z),
		mass / 12.0 * (size.x * size.x + size.z * size.z),
		mass / 12.0 * (size.x * size.x + size.y * size.y))


## Splits a box-shaped hull into small cube cells and returns the centre of
## each cell, measured from the centre of the box. (Bookkeeping, no physics.)
static func make_box_cells(size: Vector3, cell_size: float) -> PackedVector3Array:
	var cells := PackedVector3Array()
	var nx := roundi(size.x / cell_size)
	var ny := roundi(size.y / cell_size)
	var nz := roundi(size.z / cell_size)
	for ix in nx:
		for iy in ny:
			for iz in nz:
				cells.append(Vector3(
					(ix + 0.5) * cell_size - size.x * 0.5,
					(iy + 0.5) * cell_size - size.y * 0.5,
					(iz + 0.5) * cell_size - size.z * 0.5))
	return cells


## Law: Archimedes' principle summed over all hull cells, plus linear water
## damping on each wet cell. Returns the total force, the total torque about
## the body's centre, and the displaced water mass.
static func hull_water_forces(body_transform: Transform3D, linear_velocity: Vector3,
		angular_velocity: Vector3, cells: PackedVector3Array, cell_size: float,
		water_level: float, water_density: float, gravity: float, damping_rate: float) -> Dictionary:
	var total_force := Vector3.ZERO
	var total_torque := Vector3.ZERO
	var total_displaced := 0.0
	var cell_volume := cell_size * cell_size * cell_size
	var basis := body_transform.basis
	var origin_y := body_transform.origin.y
	for local_center in cells:
		var arm: Vector3 = basis * local_center
		var fraction := cell_submerged_fraction(origin_y + arm.y, cell_size, water_level)
		if fraction <= 0.0:
			continue
		var volume := cell_volume * fraction
		var cell_mass := displaced_mass(volume, water_density)
		var force := buoyant_force(volume, water_density, gravity)
		force += water_damping_force(damping_rate, cell_mass,
			point_velocity(linear_velocity, angular_velocity, arm))
		total_force += force
		total_torque += torque(arm, force)
		total_displaced += cell_mass
	return {"force": total_force, "torque": total_torque, "displaced_mass": total_displaced}
