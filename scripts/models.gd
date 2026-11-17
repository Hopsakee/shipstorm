extends RefCounted
## Looks only: builds the simple low-poly shapes of the game out of boxes,
## balls and cylinders in flat colours: sailors, Jesus, the barrel, the wheel
## and the mast. Nothing here affects the physics. Colours come from
## tuning.gd; the proportions of the little figures are set here.

const Tuning = preload("res://scripts/tuning.gd")


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material


static func _add(parent: Node3D, mesh: Mesh, color: Color, at: Vector3,
		turned := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _material(color)
	part.position = at
	part.rotation_degrees = turned
	parent.add_child(part)
	return part


static func ball(parent: Node3D, radius: float, color: Color, at: Vector3,
		squash := Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var part := _add(parent, mesh, color, at)
	part.scale = squash
	return part


static func tube(parent: Node3D, radius_top: float, radius_bottom: float, height: float,
		color: Color, at: Vector3, turned := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.height = height
	mesh.radial_segments = 16
	return _add(parent, mesh, color, at, turned)


static func block(parent: Node3D, size: Vector3, color: Color, at: Vector3,
		turned := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, color, at, turned)


static func ring(parent: Node3D, inner: float, outer: float, color: Color, at: Vector3,
		turned := Vector3.ZERO) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	return _add(parent, mesh, color, at, turned)


## A little person facing forward (towards -z), feet on the ground at y = 0.
## `shirt` is the body colour, `hat` the colour of the cap ("" = no cap).
static func person(shirt: Color, with_hat: bool, hair := false) -> Node3D:
	var figure := Node3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.23
	body.height = 0.95
	_add(figure, body, shirt, Vector3(0.0, 0.5, 0.0))
	# Belt and feet.
	tube(figure, 0.24, 0.24, 0.07, Tuning.WOOD_DARK_COLOR, Vector3(0.0, 0.42, 0.0))
	for side in [-1.0, 1.0]:
		ball(figure, 0.1, Tuning.WOOD_DARK_COLOR, Vector3(side * 0.11, 0.06, -0.05), Vector3(1.0, 0.6, 1.5))
		# Arms hanging at the sides.
		var arm := CapsuleMesh.new()
		arm.radius = 0.07
		arm.height = 0.45
		_add(figure, arm, shirt, Vector3(side * 0.28, 0.62, 0.0), Vector3(0.0, 0.0, side * 14.0))
		ball(figure, 0.075, Tuning.SKIN_COLOR, Vector3(side * 0.33, 0.4, 0.0))
		# Eyes.
		ball(figure, 0.035, Tuning.EYE_COLOR, Vector3(side * 0.08, 1.2, -0.185))
	ball(figure, 0.21, Tuning.SKIN_COLOR, Vector3(0.0, 1.16, 0.0))
	if with_hat:
		# A knitted cap in a darker shade of the shirt, with a bobble.
		ball(figure, 0.22, shirt.darkened(0.35), Vector3(0.0, 1.25, 0.02), Vector3(1.0, 0.75, 1.0))
		ball(figure, 0.06, shirt.lightened(0.4), Vector3(0.0, 1.43, 0.02))
	if hair:
		ball(figure, 0.225, Tuning.HAIR_COLOR, Vector3(0.0, 1.2, 0.05), Vector3(1.0, 0.95, 1.0))
		ball(figure, 0.13, Tuning.HAIR_COLOR, Vector3(0.0, 1.05, -0.12), Vector3(1.0, 0.8, 0.7))
	return figure


## The barrel lying on its side, its axis along x so that it rolls along z.
static func barrel(radius: float) -> Node3D:
	var root := Node3D.new()
	var turned := Vector3(0.0, 0.0, 90.0)
	tube(root, radius * 0.86, radius * 0.86, radius * 2.4, Tuning.BARREL_COLOR, Vector3.ZERO, turned)
	tube(root, radius, radius, radius * 1.3, Tuning.BARREL_COLOR, Vector3.ZERO, turned)
	for side in [-1.0, 1.0]:
		tube(root, radius * 1.02, radius * 1.02, radius * 0.16, Tuning.WOOD_DARK_COLOR,
			Vector3(side * radius * 0.6, 0.0, 0.0), turned)
		# A mark on each end, so you can see it roll.
		block(root, Vector3(0.02, radius * 1.4, radius * 0.18), Tuning.WOOD_DARK_COLOR,
			Vector3(side * radius * 1.2, 0.0, 0.0))
	return root


## The ship's wheel on its post. Returns [the whole thing, the part that turns].
static func wheel() -> Array:
	var root := Node3D.new()
	tube(root, 0.06, 0.09, 0.9, Tuning.WOOD_DARK_COLOR, Vector3(0.0, 0.45, 0.0))
	var spinner := Node3D.new()
	spinner.position = Vector3(0.0, 0.95, 0.08)
	root.add_child(spinner)
	ring(spinner, 0.24, 0.31, Tuning.WHEEL_COLOR, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	ball(spinner, 0.07, Tuning.WOOD_DARK_COLOR, Vector3.ZERO)
	for i in 4:
		block(spinner, Vector3(0.78, 0.045, 0.045), Tuning.WHEEL_COLOR, Vector3.ZERO, Vector3(0.0, 0.0, i * 45.0))
	return [root, spinner]


## The mast with its yard, a furled sail, a little flag and a lantern that gives light.
static func mast(height: float) -> Node3D:
	var root := Node3D.new()
	tube(root, 0.06, 0.1, height, Tuning.WOOD_DARK_COLOR, Vector3(0.0, height * 0.5, 0.0))
	var yard_height := height * 0.82
	tube(root, 0.04, 0.04, 3.4, Tuning.WOOD_DARK_COLOR, Vector3(0.0, yard_height, 0.0), Vector3(0.0, 0.0, 90.0))
	tube(root, 0.13, 0.13, 3.0, Tuning.SAIL_COLOR, Vector3(0.0, yard_height - 0.16, 0.0), Vector3(0.0, 0.0, 90.0))
	for x in [-1.1, -0.4, 0.4, 1.1]:
		tube(root, 0.14, 0.14, 0.05, Tuning.WOOD_DARK_COLOR, Vector3(x, yard_height - 0.16, 0.0), Vector3(0.0, 0.0, 90.0))
	block(root, Vector3(0.02, 0.22, 0.5), Tuning.CUSHION_COLOR, Vector3(0.0, height - 0.12, 0.3))
	# The lantern, hung on the mast above the sailors' heads.
	block(root, Vector3(0.03, 0.03, 0.4), Tuning.WOOD_DARK_COLOR, Vector3(0.0, 2.45, 0.2))
	var lamp := ball(root, 0.11, Tuning.LANTERN_COLOR, Vector3(0.0, 2.3, 0.4))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Tuning.LANTERN_COLOR
	glow.emission_enabled = true
	glow.emission = Tuning.LANTERN_COLOR
	glow.emission_energy_multiplier = 2.5
	lamp.material_override = glow
	var light := OmniLight3D.new()
	light.light_color = Tuning.LANTERN_COLOR
	light.light_energy = Tuning.LANTERN_LIGHT_ENERGY
	light.omni_range = Tuning.LANTERN_LIGHT_RANGE
	light.position = Vector3(0.0, 2.3, 0.4)
	root.add_child(light)
	return root
