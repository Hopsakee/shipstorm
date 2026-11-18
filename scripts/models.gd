extends RefCounted
## Looks only: builds the simple low-poly shapes of the game out of boxes,
## balls and cylinders in flat colours, in the style of a fishing boat on the
## Sea of Galilee in the first century: fishermen in tunics and head cloths,
## clay storage jars, a steering oar, a mast with a furled square sail, nets
## and baskets. Nothing here affects the physics. Colours come from
## tuning.gd; the proportions of the little figures are set here.

const Tuning = preload("res://scripts/tuning.gd")


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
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


## A straight rod (a rope, a spar, an oar shaft) from one point to another.
static func rod(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var part := tube(parent, radius, radius, from.distance_to(to), color, (from + to) * 0.5)
	var along := (to - from).normalized()
	if absf(along.dot(Vector3.UP)) < 0.999:
		part.quaternion = Quaternion(Vector3.UP, along)
	return part


## A fisherman facing forward (towards -z), feet on the ground at y = 0: a
## knee-length tunic in his own colour with a rope belt, bare arms, sandals,
## a head cloth with a band, and a beard.
static func person(tunic: Color, head_cloth := true) -> Node3D:
	var figure := Node3D.new()
	# The tunic: wider at the hem than at the shoulders.
	tube(figure, 0.2, 0.3, 0.75, tunic, Vector3(0.0, 0.55, 0.0))
	ball(figure, 0.2, tunic, Vector3(0.0, 0.92, 0.0), Vector3(1.05, 0.6, 1.0))
	tube(figure, 0.245, 0.255, 0.05, Tuning.TUNIC_SASH_COLOR, Vector3(0.0, 0.62, 0.0))
	for side in [-1.0, 1.0]:
		# Legs and sandals below the hem.
		tube(figure, 0.07, 0.07, 0.2, Tuning.SKIN_COLOR, Vector3(side * 0.11, 0.1, 0.0))
		ball(figure, 0.09, Tuning.SANDAL_COLOR, Vector3(side * 0.11, 0.03, -0.05), Vector3(1.0, 0.45, 1.6))
		# Short sleeves and bare arms.
		ball(figure, 0.1, tunic, Vector3(side * 0.24, 0.88, 0.0))
		var arm := CapsuleMesh.new()
		arm.radius = 0.06
		arm.height = 0.42
		_add(figure, arm, Tuning.SKIN_COLOR, Vector3(side * 0.29, 0.66, 0.0), Vector3(0.0, 0.0, side * 12.0))
		# Eyes.
		ball(figure, 0.033, Tuning.EYE_COLOR, Vector3(side * 0.075, 1.2, -0.175))
	ball(figure, 0.2, Tuning.SKIN_COLOR, Vector3(0.0, 1.16, 0.0))
	# Beard.
	ball(figure, 0.15, Tuning.HAIR_COLOR, Vector3(0.0, 1.06, -0.09), Vector3(1.0, 0.75, 0.7))
	if head_cloth:
		# A head cloth in a lighter shade of the tunic, held by a dark band, hanging down the neck.
		var cloth := tunic.lightened(0.55)
		ball(figure, 0.215, cloth, Vector3(0.0, 1.22, 0.03), Vector3(1.0, 0.85, 1.0))
		block(figure, Vector3(0.34, 0.3, 0.06), cloth, Vector3(0.0, 1.03, 0.19))
		tube(figure, 0.218, 0.218, 0.04, tunic.darkened(0.45), Vector3(0.0, 1.27, 0.02))
	else:
		# Long hair.
		ball(figure, 0.215, Tuning.HAIR_COLOR, Vector3(0.0, 1.2, 0.05))
		block(figure, Vector3(0.32, 0.26, 0.08), Tuning.HAIR_COLOR, Vector3(0.0, 1.04, 0.17))
	return figure


## Jesus: a long white tunic with a dark red mantle over one shoulder, long hair and beard.
static func teacher() -> Node3D:
	var figure := person(Tuning.JESUS_COLOR, false)
	tube(figure, 0.3, 0.33, 0.3, Tuning.JESUS_COLOR, Vector3(0.0, 0.2, 0.0))
	block(figure, Vector3(0.14, 0.78, 0.5), Tuning.JESUS_SASH_COLOR, Vector3(0.05, 0.62, 0.0), Vector3(0.0, 0.0, 28.0))
	return figure


## A big clay storage jar lying on its side (the "barrel"), its axis along x
## so that it rolls along z.
static func barrel(radius: float) -> Node3D:
	var root := Node3D.new()
	var turned := Vector3(0.0, 0.0, 90.0)
	ball(root, radius, Tuning.BARREL_COLOR, Vector3.ZERO, Vector3(1.25, 1.0, 1.0))
	tube(root, radius * 0.45, radius * 0.6, radius * 0.5, Tuning.BARREL_COLOR, Vector3(radius * 1.15, 0.0, 0.0), turned)
	tube(root, radius * 0.55, radius * 0.5, radius * 0.1, Tuning.BARREL_COLOR.darkened(0.3),
		Vector3(radius * 1.4, 0.0, 0.0), turned)
	# Painted bands and two handles, so you can see it roll.
	for x in [-0.45, 0.2]:
		tube(root, radius * 0.99, radius * 0.99, radius * 0.1, Tuning.BARREL_COLOR.darkened(0.4),
			Vector3(radius * x, 0.0, 0.0), turned)
	for side in [-1.0, 1.0]:
		ring(root, radius * 0.1, radius * 0.22, Tuning.BARREL_COLOR.darkened(0.3),
			Vector3(radius * 0.85, side * radius * 0.75, 0.0), Vector3(90.0, 0.0, 0.0))
	return root


## The steering oar on the starboard quarter. Returns [the whole thing, the
## part that swings when a sailor steers, the grip that lights up when held].
static func steering_oar() -> Array:
	var root := Node3D.new()
	# The fork it rests in, on the hull's edge.
	block(root, Vector3(0.1, 0.25, 0.1), Tuning.WOOD_DARK_COLOR, Vector3(0.0, 0.1, 0.0))
	var swing := Node3D.new()
	swing.position = Vector3(0.0, 0.25, 0.0)
	root.add_child(swing)
	# Shaft from the grip inboard, over the edge, down into the water astern.
	var grip_end := Vector3(-0.75, 0.55, -0.35)
	var blade_end := Vector3(0.75, -1.5, 2.1)
	rod(swing, grip_end, blade_end, 0.045, Tuning.WOOD_LIGHT_COLOR)
	var blade := rod(swing, blade_end * 0.66, blade_end, 0.22, Tuning.WOOD_LIGHT_COLOR)
	blade.scale = Vector3(1.0, 1.0, 0.18)
	var grip := ring(swing, 0.07, 0.12, Tuning.WHEEL_HELD_COLOR, grip_end)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Tuning.WHEEL_HELD_COLOR
	glow.emission_enabled = true
	glow.emission = Tuning.WHEEL_HELD_COLOR
	glow.emission_energy_multiplier = 2.0
	grip.material_override = glow
	grip.scale = Vector3.ONE * 2.2
	grip.visible = false
	return [root, swing, grip]


## The mast with its yard, a furled square sail, and an oil lamp that gives
## light. `stays` are points (measured from the foot of the mast) that ropes
## run to from the masthead.
static func mast(height: float, stays: Array) -> Node3D:
	var root := Node3D.new()
	tube(root, 0.06, 0.11, height, Tuning.WOOD_DARK_COLOR, Vector3(0.0, height * 0.5, 0.0))
	var yard_height := height * 0.84
	var half: float = Tuning.SAIL_WIDTH * 0.5
	rod(root, Vector3(-half - 0.25, yard_height + 0.1, 0.0), Vector3(half + 0.25, yard_height + 0.1, 0.0), 0.05, Tuning.WOOD_DARK_COLOR)
	# The sail, rolled up along the yard and tied with cords.
	rod(root, Vector3(-half, yard_height - 0.07, 0.0), Vector3(half, yard_height - 0.07, 0.0), 0.13, Tuning.SAIL_COLOR)
	for i in 6:
		tube(root, 0.14, 0.14, 0.04, Tuning.ROPE_COLOR, Vector3(lerpf(-half, half, (i + 0.5) / 6.0), yard_height - 0.07, 0.0), Vector3(0.0, 0.0, 90.0))
	var top := Vector3(0.0, height - 0.05, 0.0)
	for stay in stays:
		rod(root, top, stay, 0.015, Tuning.ROPE_COLOR)
	# A clay oil lamp hung on the mast.
	rod(root, Vector3(0.0, 2.5, 0.0), Vector3(0.0, 2.45, 0.42), 0.02, Tuning.WOOD_DARK_COLOR)
	rod(root, Vector3(0.0, 2.45, 0.4), Vector3(0.0, 2.25, 0.4), 0.008, Tuning.ROPE_COLOR)
	ball(root, 0.09, Tuning.BARREL_COLOR, Vector3(0.0, 2.18, 0.4), Vector3(1.2, 0.6, 1.2))
	var flame := ball(root, 0.06, Tuning.LANTERN_COLOR, Vector3(0.0, 2.27, 0.45), Vector3(0.7, 1.4, 0.7))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Tuning.LANTERN_COLOR
	glow.emission_enabled = true
	glow.emission = Tuning.LANTERN_COLOR
	glow.emission_energy_multiplier = 3.0
	flame.material_override = glow
	var light := OmniLight3D.new()
	light.light_color = Tuning.LANTERN_COLOR
	light.light_energy = Tuning.LANTERN_LIGHT_ENERGY
	light.omni_range = Tuning.LANTERN_LIGHT_RANGE
	light.position = Vector3(0.0, 2.27, 0.45)
	root.add_child(light)
	return root


## A heap of fishing net with cork floats.
static func net_heap() -> Node3D:
	var root := Node3D.new()
	for lump in [Vector3(0.0, 0.1, 0.0), Vector3(0.05, 0.14, 0.3), Vector3(-0.03, 0.09, -0.3), Vector3(0.04, 0.2, 0.1)]:
		ball(root, 0.2, Tuning.NET_COLOR, lump, Vector3(0.8, 0.55, 1.2))
	for i in 6:
		ball(root, 0.04, Tuning.WOOD_DARK_COLOR, Vector3(0.1, 0.22, -0.4 + i * 0.16))
	return root


## A woven basket with the day's catch.
static func fish_basket() -> Node3D:
	var root := Node3D.new()
	tube(root, 0.22, 0.17, 0.26, Tuning.BASKET_COLOR, Vector3(0.0, 0.13, 0.0))
	tube(root, 0.235, 0.235, 0.03, Tuning.BASKET_COLOR.darkened(0.3), Vector3(0.0, 0.26, 0.0))
	for i in 4:
		var fish := ball(root, 0.07, Tuning.FISH_COLOR, Vector3(-0.08 + i * 0.05, 0.27, -0.06 + (i % 2) * 0.1),
			Vector3(0.6, 0.45, 2.0))
		fish.rotation_degrees.y = i * 40.0
	return root


## A coil of rope.
static func rope_coil() -> Node3D:
	var root := Node3D.new()
	for i in 3:
		ring(root, 0.13, 0.2, Tuning.ROPE_COLOR, Vector3(0.0, 0.035 + i * 0.05, 0.0))
	return root


## A rounded hill for the far shore of the lake.
static func hill(parent: Node3D, at: Vector3, width: float, height: float, color: Color) -> void:
	var part := ball(parent, 1.0, color, at, Vector3(width, height, width * 0.6))
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
