extends "res://scripts/cargo.gd"
## The loose barrel. While chocked at its home spot it stays put. When it
## breaks loose it rolls over the floor of the ship: downhill when the ship
## leans (rolling cylinder on a slope), slowed by rolling resistance, and
## pushed by sailors who walk against it (Newton's second law). Its weight
## presses on the ship wherever it is, so a barrel on the low side makes the
## lean worse. Pushed back to its home spot, it is chocked again.

const Tuning = preload("res://scripts/tuning.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Models = preload("res://scripts/models.gd")

var loose := false
## Spot in the ship: x = metres to starboard, y = metres towards the stern.
var deck_position := Vector2.ZERO
## Speed over the floor in m/s, same directions.
var velocity := Vector2.ZERO
var _turner: Node3D    # looks: turns the barrel to face the way it rolls
var _roller: Node3D    # looks: spins the barrel as it rolls


func setup() -> void:
	mass = Tuning.BARREL_MASS
	center_height = Tuning.BARREL_RADIUS
	_turner = Node3D.new()
	_turner.position.y = Tuning.BARREL_RADIUS
	add_child(_turner)
	_roller = Models.barrel(Tuning.BARREL_RADIUS)
	_turner.add_child(_roller)
	_place(Tuning.BARREL_HOME)


func _place(spot: Vector2) -> void:
	deck_position = spot
	position = Vector3(spot.x, HullShape.inner_bottom_y(spot.x), spot.y)


## The barrel breaks loose and starts rolling in a direction.
func break_loose(direction: Vector2) -> void:
	loose = true
	velocity = direction.normalized() * Tuning.BARREL_KICK_SPEED


## One time step. `ship_basis` says how the ship lies in the world. `pushes`
## is a list of directions (length 0..1) in which sailors touching the
## barrel are walking.
func step(delta: float, ship_basis: Basis, pushes: Array) -> void:
	if not loose:
		return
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
	_place(spot)
	# Pushed back home: chocked in place again.
	if spot.distance_to(Tuning.BARREL_HOME) <= Tuning.BARREL_HOME_RADIUS and pushes.size() > 0:
		loose = false
		velocity = Vector2.ZERO
		_place(Tuning.BARREL_HOME)


## Is a sailor at this spot close enough to push the barrel?
func touches(spot: Vector2) -> bool:
	return spot.distance_to(deck_position) <= Tuning.BARREL_RADIUS + Tuning.SAILOR_BODY_RADIUS + Tuning.BARREL_TOUCH_MARGIN


## Looks only: the barrel lies across the way it rolls and spins as fast as it rolls.
func _process(delta: float) -> void:
	if velocity.length() > 0.05:
		_turner.rotation.y = atan2(velocity.x, velocity.y)
		_roller.rotation.x += velocity.length() / Tuning.BARREL_RADIUS * delta
