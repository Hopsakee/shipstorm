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


## Law: Torricelli's law. Water runs out of (or into) a hole with the speed it
## would get by falling from the height of the water above the hole:
## v = sqrt(2 * g * h). `head` is that height h in metres.
static func torricelli_speed(head: float, gravity: float) -> float:
	return sqrt(2.0 * gravity * maxf(head, 0.0))


## Law: Torricelli's law for the flow through a hole, Q = C * A * sqrt(2 g h),
## in cubic metres per second. A is the area of the hole and C the discharge
## coefficient of the hole. The head h is the height difference between the
## water surface on the outside and whatever is on the inside of the hole:
## the hole itself when it is dry inside, or the inside water surface when
## that covers the hole. Positive = water comes in. If the inside water
## stands higher than the outside water, the same law makes it run out.
static func hole_inflow(hole_area: float, discharge_coefficient: float, outside_level: float,
		inside_level: float, hole_height: float, gravity: float) -> float:
	var outside := maxf(outside_level, hole_height)
	var inside := maxf(inside_level, hole_height)
	var head := outside - inside
	return signf(head) * discharge_coefficient * hole_area * torricelli_speed(absf(head), gravity)


## Law: the weir equation (Poleni). Water pouring over an edge that lies a
## height h below the water surface flows at q = C * (2/3) * sqrt(2 g) * h^1.5
## cubic metres per second for every metre of edge. Nothing flows if the
## water surface is below the edge.
static func weir_flow_per_metre(head: float, coefficient: float, gravity: float) -> float:
	if head <= 0.0:
		return 0.0
	return coefficient * (2.0 / 3.0) * sqrt(2.0 * gravity) * pow(head, 1.5)


## Law: linear (Airy) wave theory for deep water. A wave with a given length
## from crest to crest moves with angular speed omega = sqrt(g * k), where
## k = 2 * pi / wavelength.
static func wave_angular_speed(wavelength: float, gravity: float) -> float:
	return sqrt(gravity * TAU / wavelength)


## Law: linear (Airy) wave theory. The height of the sea surface above its
## rest level is a travelling sine wave: a * cos(k * distance - phase), with
## `distance` measured along the direction the wave travels.
static func wave_height(amplitude: float, wavelength: float, distance: float, phase: float) -> float:
	return amplitude * cos(TAU / wavelength * distance - phase)


## Law: linear (Airy) wave theory. Water in a wave moves in circles; its
## speed is amplitude * omega. Averaged over a wave, speed squared is half of
## that squared.
static func wave_mean_speed_squared(amplitude: float, wavelength: float, gravity: float) -> float:
	var speed := amplitude * wave_angular_speed(wavelength, gravity)
	return 0.5 * speed * speed


## Law: the Munk moment. A long body in a flow that meets it at an angle is
## turned broadside to the flow: N = 1/2 * rho * U^2 * volume * factor * sin(2 * angle).
## The factor is about 0.9 for a slender hull. This is why a ship left alone
## in waves ends up sideways to them.
static func munk_moment(density: float, speed_squared: float, volume: float, factor: float,
		angle: float) -> float:
	return 0.5 * density * speed_squared * volume * factor * sin(2.0 * angle)


## Law: a solid cylinder rolling on a slope without slipping accelerates at
## 2/3 of the part of gravity that points along the slope (the other third
## goes into spinning it up, because its moment of inertia is 1/2 m r^2).
static func rolling_cylinder_acceleration(gravity_along_slope: Vector2) -> Vector2:
	return gravity_along_slope * (2.0 / 3.0)


## Law: rolling resistance, F = c * N: a rolling object is braked by a force
## equal to a small fraction c of the force pressing it onto the floor.
## Returned as a deceleration (force divided by mass), so it is c * g_normal.
static func rolling_resistance_deceleration(coefficient: float, gravity_normal: float) -> float:
	return coefficient * maxf(gravity_normal, 0.0)


## Law: Coulomb friction. Something standing on a leaning floor stays put as
## long as the pull of gravity along the floor is less than grip * the force
## pressing it onto the floor. Past that it slides, and speeds up with
## what is left: a = g_along - grip * g_normal (against the motion).
## `velocity` is how it already moves. Returns the acceleration along the floor.
static func sliding_acceleration(gravity_along: Vector2, gravity_normal: float, grip: float,
		velocity: Vector2) -> Vector2:
	var friction := grip * maxf(gravity_normal, 0.0)
	if velocity.length() > 0.0:
		return gravity_along - velocity.normalized() * friction
	if gravity_along.length() <= friction:
		return Vector2.ZERO
	return gravity_along - gravity_along.normalized() * friction


## Law: Torricelli's law, turned round: a jet of water driven by a head h can
## rise to (at most) that same height h. Used to draw the jet from a leak.
static func jet_height(head: float) -> float:
	return maxf(head, 0.0)


## Law: the drag equation. A sheet held in a wind is pushed with a force
## F = 1/2 * rho * C * A * v^2, along the wind. rho is the density of air,
## C the drag coefficient, A the area and v the wind speed.
static func wind_force(air_density: float, drag: float, area: float, wind_speed: float) -> float:
	return 0.5 * air_density * drag * area * wind_speed * wind_speed


## Law: Newton's second law, a = F / m.
static func acceleration(force: Vector2, mass: float) -> Vector2:
	return force / mass


## Law: conservation of momentum in a perfectly inelastic collision. Two
## bodies that catch hold of each other move on together with
## v = (m1 * v1 + m2 * v2) / (m1 + m2).
static func shared_velocity(mass_a: float, velocity_a: Vector2, mass_b: float, velocity_b: Vector2) -> Vector2:
	return (mass_a * velocity_a + mass_b * velocity_b) / (mass_a + mass_b)


## Law: Coulomb friction for two bodies moving as one, where only one of them
## grips the floor. A sailor holding a rolling jar: only the sailor's feet
## press on the floor with friction, but gravity pulls on both. Per kilogram of
## the pair the friction is grip * g_normal * m_feet / (m_feet + m_other), so it
## works like a smaller grip for the pair. Returns that grip.
static func shared_grip(grip: float, mass_on_feet: float, mass_other: float) -> float:
	return grip * mass_on_feet / (mass_on_feet + mass_other)


## Geometry: a bucket dipped into shallow water takes its opening area times
## the water depth, and never more than a full bucket.
static func scoop_volume(water_depth: float, bucket_area: float, bucket_volume: float) -> float:
	return clampf(bucket_area * water_depth, 0.0, bucket_volume)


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


## Law: parallel axis theorem (Steiner) for a small heavy object at a distance
## from the turning centre: it adds I = m * d^2, with d the distance to the axis.
static func point_mass_inertia(mass: float, at: Vector3) -> Vector3:
	return Vector3(
		mass * (at.y * at.y + at.z * at.z),
		mass * (at.x * at.x + at.z * at.z),
		mass * (at.x * at.x + at.y * at.y))


## Splits a box-shaped region into small cells and keeps the cells that lie
## (partly) inside a shape. `inside` answers for any point whether it belongs
## to the shape. For each kept cell it returns the centre and the part of the
## cell that lies inside the shape (0..1), measured by testing a grid of
## points in the cell. (Bookkeeping, no physics.)
static func make_shaped_cells(low: Vector3, high: Vector3, cell: Vector3,
		samples: int, inside: Callable) -> Dictionary:
	var centers := PackedVector3Array()
	var parts := PackedFloat32Array()
	var nx := roundi((high.x - low.x) / cell.x)
	var ny := roundi((high.y - low.y) / cell.y)
	var nz := roundi((high.z - low.z) / cell.z)
	for ix in nx:
		for iy in ny:
			for iz in nz:
				var center := low + Vector3((ix + 0.5) * cell.x, (iy + 0.5) * cell.y, (iz + 0.5) * cell.z)
				var hits := 0
				for sx in samples:
					for sy in samples:
						var offset := Vector3(((sx + 0.5) / samples - 0.5) * cell.x,
							((sy + 0.5) / samples - 0.5) * cell.y, 0.0)
						if inside.call(center + offset):
							hits += 1
				if hits > 0:
					centers.append(center)
					parts.append(float(hits) / (samples * samples))
	return {"centers": centers, "parts": parts}


## How much liquid a set of cells holds when the liquid surface is at height
## `level`, and how fast that amount grows when the level rises (which is the
## area of the liquid surface). Returns (volume, surface area). Geometry only.
static func liquid_volume_and_surface(level: float, cell_heights: PackedFloat32Array,
		cell_parts: PackedFloat32Array, cell_height: float, cell_volume: float) -> Vector2:
	var full := 0.0
	var partly := 0.0
	var surface := 0.0
	var half := cell_height * 0.5
	for i in cell_heights.size():
		var depth := level - (cell_heights[i] - half)
		if depth <= 0.0:
			continue
		if depth >= cell_height:
			full += cell_parts[i]
		else:
			partly += cell_parts[i] * depth
			surface += cell_parts[i]
	return Vector2((full + partly / cell_height) * cell_volume, surface * cell_volume / cell_height)


## Law: hydrostatic equilibrium. A liquid at rest under gravity has a flat,
## level surface. Given how much liquid there is, this finds the height of
## that surface inside a container made of cells. It is found by trying
## heights until the volume below the surface matches (Newton's method with a
## safety net), starting from `guess`.
static func liquid_level(volume: float, cell_heights: PackedFloat32Array,
		cell_parts: PackedFloat32Array, cell_height: float, cell_volume: float, guess: float) -> float:
	var low := INF
	var high := -INF
	for y in cell_heights:
		low = minf(low, y)
		high = maxf(high, y)
	low -= cell_height * 0.5
	high += cell_height * 0.5
	var level := clampf(guess, low, high)
	for i in 60:
		var found := liquid_volume_and_surface(level, cell_heights, cell_parts, cell_height, cell_volume)
		var excess := found.x - volume
		if absf(excess) < 1e-9:
			break
		if excess > 0.0:
			high = level
		else:
			low = level
		var next := level - excess / found.y if found.y > 0.0 else INF
		level = next if next > low and next < high else (low + high) * 0.5
	return level


## Law: Newton's law of gravity (W = m * g) applied to the liquid in every cell
## of a container, with the liquid surface at height `level`. `arms` are the
## cell centres measured from the body's centre; `cell_heights` their heights.
## Returns the total weight force, its torque about the body's centre, and the
## liquid's centre of mass (as an arm from the body's centre).
static func liquid_weight_forces(level: float, arms: PackedVector3Array,
		cell_heights: PackedFloat32Array, cell_parts: PackedFloat32Array, cell_height: float,
		cell_volume: float, liquid_density: float, gravity: float) -> Dictionary:
	var total_force := Vector3.ZERO
	var total_torque := Vector3.ZERO
	var mass_sum := 0.0
	var moment_sum := Vector3.ZERO
	for i in arms.size():
		var fraction := cell_submerged_fraction(cell_heights[i], cell_height, level)
		if fraction <= 0.0:
			continue
		var cell_mass := liquid_density * cell_volume * cell_parts[i] * fraction
		var force := weight_force(cell_mass, gravity)
		total_force += force
		total_torque += torque(arms[i], force)
		mass_sum += cell_mass
		moment_sum += arms[i] * cell_mass
	var center := moment_sum / mass_sum if mass_sum > 0.0 else Vector3.ZERO
	return {"force": total_force, "torque": total_torque, "mass": mass_sum, "center": center}


## Law: Archimedes' principle summed over all hull cells, plus linear water
## damping on each wet cell. The sea surface may carry a wave (Airy theory):
## each cell is under water as far as the sea surface stands above it at
## that place. Returns the total force, the total torque about the body's
## centre, and the displaced water mass.
static func hull_water_forces(body_transform: Transform3D, linear_velocity: Vector3,
		angular_velocity: Vector3, cells: PackedVector3Array, cell_parts: PackedFloat32Array,
		cell: Vector3, water_level: float, water_density: float, gravity: float,
		damping_rate: float, wave_amplitude := 0.0, wave_length := 1.0,
		wave_direction := Vector2.ZERO, wave_phase := 0.0) -> Dictionary:
	var total_force := Vector3.ZERO
	var total_torque := Vector3.ZERO
	var total_displaced := 0.0
	var cell_volume := cell.x * cell.y * cell.z
	var basis := body_transform.basis
	var origin := body_transform.origin
	var wavy := wave_amplitude > 0.0
	var surface := water_level
	for i in cells.size():
		var arm: Vector3 = basis * cells[i]
		if wavy:
			surface = water_level + wave_height(wave_amplitude, wave_length,
				wave_direction.x * (origin.x + arm.x) + wave_direction.y * (origin.z + arm.z), wave_phase)
		var fraction := cell_submerged_fraction(origin.y + arm.y, cell.y, surface)
		if fraction <= 0.0:
			continue
		var volume := cell_volume * cell_parts[i] * fraction
		var cell_mass := displaced_mass(volume, water_density)
		var force := buoyant_force(volume, water_density, gravity)
		force += water_damping_force(damping_rate, cell_mass,
			point_velocity(linear_velocity, angular_velocity, arm))
		total_force += force
		total_torque += torque(arm, force)
		total_displaced += cell_mass
	return {"force": total_force, "torque": total_torque, "displaced_mass": total_displaced}
