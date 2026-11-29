extends "res://scripts/cargo.gd"
## A storage jar, the "barrel" of the build plan. It stands at its own home
## spot, tied down with a rope. The rope works loose in the storm; when it
## has gone slack the barrel breaks loose and rolls over the floor of the
## ship: downhill when the ship leans (rolling cylinder on a slope), slowed
## by rolling resistance, and pushed by sailors who walk against it
## (Newton's second law). Its weight presses on the ship wherever it is, so
## a barrel on the low side makes the lean worse. Pushed back to its home
## spot it is wedged in place, and a sailor can tie it down again.
## A player can also catch a rolling barrel by holding the button next to it:
## sailor and barrel then move on together at the speed that conservation of
## momentum gives, and the sailor carries it along until they let go or it is
## back home. While a barrel is loose, a yellow ring on the floor shows where
## it belongs.
## The rolling and catching are physics; the rope working loose is a game rule.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Models = preload("res://scripts/models.gd")

var loose := false
## How tight the rope is: 1 = freshly tied, 0 = slack (the barrel can break loose).
var rope := 1.0
## Where it belongs (x to starboard, y towards the stern).
var home := Vector2.ZERO
## Spot in the ship: x = metres to starboard, y = metres towards the stern.
var deck_position := Vector2.ZERO
## Speed over the floor in m/s, same directions.
var velocity := Vector2.ZERO
var _turner: Node3D    # looks: turns the barrel to face the way it rolls
var _roller: Node3D    # looks: spins the barrel as it rolls
## The sailor who is holding it right now (null when nobody is).
var holder = null
## Where it is held, seen from the holder's feet.
var hold_offset := Vector2.ZERO
var _rope_ring: MeshInstance3D
var _rope_material: StandardMaterial3D
var _home_ring: MeshInstance3D


func setup(home_spot: Vector2 = Tuning.BARREL_HOMES[0], rope_tightness := 1.0) -> void:
	mass = Tuning.BARREL_MASS
	center_height = Tuning.BARREL_RADIUS
	home = home_spot
	rope = rope_tightness
	_turner = Node3D.new()
	_turner.position.y = Tuning.BARREL_RADIUS
	add_child(_turner)
	_roller = Models.barrel(Tuning.BARREL_RADIUS)
	_turner.add_child(_roller)
	# The rope that ties it down: green when tight, red when nearly slack.
	_rope_ring = Models.ring(self, Tuning.BARREL_RADIUS * 1.25, Tuning.BARREL_RADIUS * 1.5,
		Tuning.ROPE_TIGHT_COLOR, Vector3(0.0, 0.04, 0.0))
	_rope_material = _rope_ring.material_override
	# Where it belongs: shown on the floor while it is loose.
	_home_ring = Models.ring(self, Tuning.BARREL_RADIUS * Tuning.HOME_RING_SIZE,
		Tuning.BARREL_RADIUS * (Tuning.HOME_RING_SIZE + Tuning.HOME_RING_WIDTH), Tuning.HOME_RING_COLOR, Vector3.ZERO)
	_place(home)


func _place(spot: Vector2) -> void:
	deck_position = spot
	position = Vector3(spot.x, HullShape.inner_bottom_y(spot.x), spot.y)


## The barrel breaks loose and starts rolling in a direction.
func break_loose(direction: Vector2) -> void:
	loose = true
	rope = 0.0
	velocity = direction.normalized() * Tuning.BARREL_KICK_SPEED


## Game rule: the rope works loose over time. Returns true at the moment it
## has gone completely slack. `wear` is how many seconds of storm passed.
func wear_rope(wear: float) -> bool:
	if loose or rope <= 0.0:
		return false
	rope = maxf(rope - wear / Tuning.ROPE_WEAR_SECONDS, 0.0)
	return rope <= 0.0


## A sailor pulls the rope tight for a time step. Only works while the
## barrel stands at its home spot.
func tighten(delta: float) -> void:
	if not loose:
		rope = minf(rope + delta / Tuning.ROPE_TIGHTEN_SECONDS, 1.0)


## One time step. `ship_basis` says how the ship lies in the world. `pushes`
## is a list of directions (length 0..1) in which sailors touching the
## barrel are walking.
func step(delta: float, ship_basis: Basis, pushes: Array) -> void:
	if not loose or holder != null:
		return   # tied down, or carried by a sailor (who moves it)
	# Gravity as the barrel feels it on the leaning floor.
	var gravity_local := ship_basis.transposed() * Vector3(0.0, -Tuning.GRAVITY, 0.0)
	var pressing := -gravity_local.y
	# The part of gravity along the floor: from the ship's lean, plus the
	# floor's own sideways slope where the hull curves up.
	var along := Vector2(gravity_local.x - pressing * HullShape.inner_bottom_slope(deck_position.x),
		gravity_local.z)
	var speed_change := Laws.rolling_cylinder_acceleration(along)
	for push in pushes:
		speed_change += Laws.acceleration(push * Tuning.BARREL_PUSH_FORCE, mass)
	velocity += speed_change * delta
	# Rolling resistance brakes it, but never makes it roll backwards.
	var brake := Laws.rolling_resistance_deceleration(Tuning.BARREL_ROLLING_RESISTANCE, pressing) * delta
	velocity = velocity.limit_length(maxf(velocity.length() - brake, 0.0))
	var spot := deck_position + velocity * delta
	# It bounces off the hull sides and ends, losing most of its speed.
	var limit := Sailor.walk_limit()
	if absf(spot.x) > limit.x:
		spot.x = clampf(spot.x, -limit.x, limit.x)
		velocity.x = -velocity.x * Tuning.BARREL_BOUNCE
	if absf(spot.y) > limit.y:
		spot.y = clampf(spot.y, -limit.y, limit.y)
		velocity.y = -velocity.y * Tuning.BARREL_BOUNCE
	# It also bounces off the mast.
	var from_mast: Vector2 = spot - Tuning.MAST_SPOT
	var clear: float = Tuning.MAST_RADIUS + Tuning.BARREL_RADIUS
	if from_mast.length() < clear and from_mast.length() > 0.001:
		var away := from_mast.normalized()
		spot = Tuning.MAST_SPOT + away * clear
		if velocity.dot(away) < 0.0:
			velocity -= away * velocity.dot(away) * (1.0 + Tuning.BARREL_BOUNCE)
	_place(spot)
	# Pushed back home: wedged in place again, but the rope is still slack.
	if spot.distance_to(home) <= Tuning.BARREL_HOME_RADIUS and pushes.size() > 0:
		loose = false
		rope = Tuning.ROPE_AFTER_PUSH
		velocity = Vector2.ZERO
		_place(home)


## A sailor catches the rolling barrel. Momentum is conserved: sailor and
## barrel move on together. Returns their shared speed (m/s, along the floor),
## which the sailor takes over.
func catch_by(sailor, sailor_velocity: Vector2, sailor_mass: float) -> Vector2:
	holder = sailor
	var apart: Vector2 = deck_position - sailor.deck_position
	if apart.length() < 0.001:
		apart = Vector2.UP
	hold_offset = apart.normalized() * (Tuning.BARREL_RADIUS + Tuning.SAILOR_BODY_RADIUS)
	velocity = Laws.shared_velocity(sailor_mass, sailor_velocity, mass, velocity)
	return velocity


## The holder has moved: the barrel goes along, at the holder's side. When it
## gets back to its home spot it is wedged in place there (rope still slack),
## and the holder lets go. Returns true at that moment.
func carry(holder_spot: Vector2, holder_velocity: Vector2) -> bool:
	velocity = holder_velocity
	var spot := holder_spot + hold_offset
	var limit := Sailor.walk_limit()
	_place(Vector2(clampf(spot.x, -limit.x, limit.x), clampf(spot.y, -limit.y, limit.y)))
	if deck_position.distance_to(home) <= Tuning.BARREL_HOME_RADIUS:
		holder = null
		loose = false
		rope = Tuning.ROPE_AFTER_PUSH
		velocity = Vector2.ZERO
		_place(home)
		return true
	return false


## The holder lets go: the barrel rolls on at the speed it was carried.
func let_go() -> void:
	holder = null


## Is a sailor at this spot close enough to push the barrel?
func touches(spot: Vector2) -> bool:
	return spot.distance_to(deck_position) <= Tuning.BARREL_RADIUS + Tuning.SAILOR_BODY_RADIUS \
		+ Tuning.BARREL_TOUCH_MARGIN


## Is a sailor at this spot close enough to tie the barrel down?
func in_reach(spot: Vector2) -> bool:
	return not loose and spot.distance_to(deck_position) <= Tuning.BARREL_TIE_REACH


## Looks only: the barrel lies across the way it rolls and spins as fast as
## it rolls; the rope shows how tight it is.
func _process(delta: float) -> void:
	if velocity.length() > 0.05:
		_turner.rotation.y = atan2(velocity.x, velocity.y)
		_roller.rotation.x += velocity.length() / Tuning.BARREL_RADIUS * delta
	_rope_ring.visible = not loose
	_home_ring.visible = loose
	if loose:
		_home_ring.position = Vector3(home.x - deck_position.x,
			HullShape.inner_bottom_y(home.x) - position.y + 0.03, home.y - deck_position.y)
	_rope_material.albedo_color = Tuning.ROPE_SLACK_COLOR.lerp(Tuning.ROPE_TIGHT_COLOR, rope)
