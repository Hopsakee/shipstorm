extends SceneTree
## Headless physics tests. Run with ./run_tests.sh
## Each test builds the real ship, puts the sailors somewhere, lets the real
## physics run until the ship lies still, and then checks the numbers.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")
const Sailor = preload("res://scripts/sailor.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Leak = preload("res://scripts/leak.gd")
const Main = preload("res://scenes/main.tscn")

const SETTLE_SECONDS := 60.0     # every case runs this long, far more than the ship needs to calm down
const STILL_SPEED := 1e-5        # m/s and rad/s: below this the ship counts as lying still
const MASS_TOLERANCE_KG := 0.05
const ANGLE_TOLERANCE_DEG := 0.001

var _failures := 0
var _side := 0.0   # how far off-centre "on one side" is: as far as a sailor can walk
var _rows: Array = [-1.5, -0.5, 0.5, 1.5]  # fore-aft spots, balanced so the ship does not pitch


func _initialize() -> void:
	_side = Sailor.walk_limit().x
	_run.call_deferred()


func _run() -> void:
	print("Godot version: ", Engine.get_version_info()["string"])
	print("Hull %.1f x %.1f x %.1f m (rounded), %.0f kg. %d sailors of %.0f kg. Total %.0f kg." % [
		Tuning.HULL_LENGTH, Tuning.HULL_BEAM, Tuning.HULL_DEPTH, Tuning.HULL_MASS,
		Tuning.SAILOR_COUNT, Tuning.SAILOR_MASS, Ship.dry_mass()])
	print("'On one side' means %.2f m from the centreline.\n" % _side)

	print("TEST 1: at rest, displaced water mass equals mass of ship and crew")
	var center: Dictionary = await _settle([0.0, 0.0, 0.0, 0.0])
	_report(center)
	_check("displaced water mass = total mass (%.3f vs %.3f kg)" % [center.displaced, Ship.dry_mass()],
		absf(center.displaced - Ship.dry_mass()) < MASS_TOLERANCE_KG)
	var by_formula: float = HullShape.displaced_mass_at_draft(center.draft)
	_check("cross-check with the exact formula for this hull shape: at the measured draft of %.4f m it gives %.1f kg (within 1%%)" % [
		center.draft, by_formula], absf(by_formula - Ship.dry_mass()) < 0.01 * Ship.dry_mass())

	print("\nTEST 2: all sailors on the centreline gives zero heel")
	_check("heel is zero (%.6f degrees)" % center.heel, absf(center.heel) < ANGLE_TOLERANCE_DEG)

	print("\nTEST 3: all sailors on one side heels to that side, mirrored for the other side")
	var right: Dictionary = await _settle([_side, _side, _side, _side])
	var left: Dictionary = await _settle([-_side, -_side, -_side, -_side])
	print("  all four to starboard (right):")
	_report(right)
	print("  all four to port (left):")
	_report(left)
	_check("sailors right -> right side goes down (heel %+.6f)" % right.heel, right.heel > 1.0)
	_check("sailors left -> left side goes down (heel %+.6f)" % left.heel, left.heel < -1.0)
	_check("mirror image: the two heels differ by %.9f degrees" % absf(right.heel + left.heel),
		absf(right.heel + left.heel) < ANGLE_TOLERANCE_DEG)
	_check("both still displace the total mass",
		absf(right.displaced - Ship.dry_mass()) < MASS_TOLERANCE_KG
		and absf(left.displaced - Ship.dry_mass()) < MASS_TOLERANCE_KG)

	print("\nTEST 4: more sailors on one side gives more heel")
	var previous: float = center.heel
	for count in range(1, 5):
		var spots: Array = [0.0, 0.0, 0.0, 0.0]
		# Fill from the middle outwards so the ship stays balanced fore-aft as well as possible.
		var order := [1, 2, 0, 3]
		for k in count:
			spots[order[k]] = _side
		var result: Dictionary = await _settle(spots)
		print("  %d sailor(s) to starboard: heel %+.4f degrees, pitch %+.4f degrees, displaced %.3f kg" % [
			count, result.heel, result.pitch, result.displaced])
		_check("%d on the side heels more than %d" % [count, count - 1], result.heel > previous + 0.1)
		previous = result.heel

	print("\nTEST 5: sailors walk and stay on the deck")
	var ship: RigidBody3D = Ship.new()
	root.add_child(ship)
	var sailor = ship.sailors[0]
	var start: Vector2 = sailor.deck_position
	sailor.walk(Vector2(1, 0), 0.1)
	_check("walking right for 0.1 s moves %.2f m (speed %.1f m/s)" % [
		sailor.deck_position.x - start.x, Tuning.SAILOR_WALK_SPEED],
		is_equal_approx(sailor.deck_position.x - start.x, Tuning.SAILOR_WALK_SPEED * 0.1))
	for i in 600:
		sailor.walk(Vector2(1, 1), 0.1)
	var limit := Sailor.walk_limit()
	_check("a sailor cannot leave the ship (stops at %.2f, %.2f m)" % [
		sailor.deck_position.x, sailor.deck_position.y],
		is_equal_approx(sailor.deck_position.x, limit.x) and is_equal_approx(sailor.deck_position.y, limit.y))
	ship.free()

	print("\nTEST 6: the game scene starts, and the switch key cycles through the four sailors")
	var main = Main.instantiate()
	root.add_child(main)
	await physics_frame
	_check("the scene has a ship with 4 sailors", main.ship.sailors.size() == 4)
	var seen := []
	for i in 5:
		seen.append(main.keyboard_sailor + 1)
		main.switch_keyboard_sailor()
	_check("keyboard sailor goes %s" % str(seen), seen == [1, 2, 3, 4, 1])
	print("  on-screen readout:\n    " + main.readout_text().replace("\n", "\n    "))
	main.free()

	print("\nTEST 7: water inside the hull counts as weight (1000 litres, crew on the centreline)")
	var wet: Dictionary = await _settle([0.0, 0.0, 0.0, 0.0], 1.0)
	_report(wet)
	_check("displaced water mass = hull + crew + inside water (%.3f vs %.3f kg)" % [wet.displaced, wet.total],
		absf(wet.displaced - wet.total) < MASS_TOLERANCE_KG and absf(wet.total - (Ship.dry_mass() + 1000.0)) < MASS_TOLERANCE_KG)
	_check("the ship lies deeper than when dry (draft %.4f m, was %.4f m)" % [wet.draft, center.draft],
		wet.draft > center.draft + 0.01)
	_check("no water lost or gained (%.6f m3)" % wet.water, absf(wet.water - 1.0) < 1e-5)
	_check("heel stays zero (%.6f degrees)" % wet.heel, absf(wet.heel) < ANGLE_TOLERANCE_DEG)

	print("\nTEST 8: inside water runs to the low side and lies level (1000 litres, crew on one side)")
	var wet_right: Dictionary = await _settle([_side, _side, _side, _side], 1.0)
	var wet_left: Dictionary = await _settle([-_side, -_side, -_side, -_side], 1.0)
	print("  crew to starboard (right):")
	_report(wet_right)
	print("  crew to port (left):")
	_report(wet_left)
	_check("crew right: the water's centre lies %.3f m to the right of the centreline" % wet_right.water_side,
		wet_right.water_side > 0.05)
	_check("crew left: the water's centre lies %.3f m to the left" % -wet_left.water_side,
		wet_left.water_side < -0.05)
	_check("the drawn water surface is level while the ship heels (height spread %.6f m)" % wet_right.surface_tilt,
		wet_right.surface_tilt < 1e-4)
	_check("mirror image: the two heels differ by %.9f degrees" % absf(wet_right.heel + wet_left.heel),
		absf(wet_right.heel + wet_left.heel) < ANGLE_TOLERANCE_DEG)
	_check("displaced water mass = total mass (%.3f vs %.3f kg)" % [wet_right.displaced, wet_right.total],
		absf(wet_right.displaced - wet_right.total) < MASS_TOLERANCE_KG)

	print("\nTEST 9: flowing water makes the heel worse (the free surface effect)")
	var frozen: Dictionary = await _settle([_side, _side, _side, _side], 1.0, false)
	print("  crew on one side, dry ship:                        heel %+.4f degrees" % right.heel)
	print("  same, 1000 litres that cannot flow (as if frozen): heel %+.4f degrees" % frozen.heel)
	print("  same, 1000 litres of flowing water:                heel %+.4f degrees" % wet_right.heel)
	_check("flowing water heels more than the same water frozen in place", wet_right.heel > frozen.heel + 0.1)
	_check("flowing water heels more than the dry ship", wet_right.heel > right.heel + 0.1)

	print("\nTEST 10: more water inside gives more heel and less freeboard (crew on one side)")
	var last_heel: float = right.heel
	var last_freeboard: float = right.freeboard
	print("     0 litres: heel %+.4f degrees, lowest edge %.3f m above the water" % [right.heel, right.freeboard])
	for litres in [500, 1000, 2000]:
		var result: Dictionary = await _settle([_side, _side, _side, _side], litres / 1000.0)
		print("  %4d litres: heel %+.4f degrees, lowest edge %.3f m above the water, water still inside %.0f litres" % [
			litres, result.heel, result.freeboard, result.water * 1000.0])
		_check("%d litres heels more and has less freeboard than the step before" % litres,
			result.heel > last_heel + 0.1 and result.freeboard < last_freeboard)
		_check("no water lost", absf(result.water * 1000.0 - litres) < 0.01)
		last_heel = result.heel
		last_freeboard = result.freeboard

	print("\nTEST 11: the hull cannot hold more than brim-full, and the bar follows the water")
	var game = Main.instantiate()
	root.add_child(game)
	await physics_frame
	_check("dry ship: bar at %.2f, text '%s'" % [game.bar_value(), game.bar_text()], game.bar_value() == 0.0)
	game.ship.add_water(game.ship.water_capacity() * 0.25)
	_check("quarter full: bar at %.2f, text '%s'" % [game.bar_value(), game.bar_text()],
		is_equal_approx(game.bar_value(), 0.25))
	game.ship.add_water(1000.0)
	_check("after pouring in far too much: %.3f m3 inside, capacity %.3f m3, bar at %.2f" % [
		game.ship.water_volume, game.ship.water_capacity(), game.bar_value()],
		is_equal_approx(game.ship.water_volume, game.ship.water_capacity()) and is_equal_approx(game.bar_value(), 1.0))
	game.ship.add_water(-1000.0)
	_check("after taking out far too much: %.3f m3 inside" % game.ship.water_volume, game.ship.water_volume == 0.0)
	game.free()

	await _leak_tests()

	print("\n%s" % ("ALL TESTS PASSED" if _failures == 0 else "%d TEST(S) FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _run_seconds(seconds: float) -> void:
	for step in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


## Depth of a leak's hole below the sea surface, in metres (negative = above the water).
func _hole_depth(ship: RigidBody3D, leak) -> float:
	return Tuning.WATER_LEVEL - (ship.global_transform * leak.position).y


## Torricelli's law worked out by hand in the test, independent of the game code.
func _torricelli_litres_per_second(depth: float) -> float:
	if depth <= 0.0:
		return 0.0
	return 1000.0 * Tuning.LEAK_DISCHARGE_COEFFICIENT * PI * Tuning.LEAK_HOLE_RADIUS \
		* Tuning.LEAK_HOLE_RADIUS * sqrt(2.0 * Tuning.GRAVITY * depth)


func _leak_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 12: a leak lets water in by Torricelli's law (hole %.0f cm across)" % (
		Tuning.LEAK_HOLE_RADIUS * 200.0))
	var ship: RigidBody3D = Ship.new()
	root.add_child(ship)
	for i in 4:
		ship.sailors[i].place(Vector2(0.0, _rows[i]))
	await _run_seconds(20.0)
	var middle = ship.add_leak(Vector2(0.0, 0.0))
	var edge = ship.add_leak(Vector2(_side, 0.0))
	var flow_middle: float = ship.leak_flow(middle) * 1000.0
	var flow_edge: float = ship.leak_flow(edge) * 1000.0
	print("  dry level ship, hole in the middle: %.3f m under the sea, water enters at %.2f m/s, %.3f litres per second" % [
		_hole_depth(ship, middle), sqrt(2.0 * Tuning.GRAVITY * _hole_depth(ship, middle)), flow_middle])
	_check("matches the law worked out by hand (%.3f litres per second)" % _torricelli_litres_per_second(_hole_depth(ship, middle)),
		absf(flow_middle - _torricelli_litres_per_second(_hole_depth(ship, middle))) < 1e-3 and flow_middle > 1.0)
	print("  hole %.1f m to the side, where the hull bottom is higher: %.3f m under the sea, %.3f litres per second" % [
		_side, _hole_depth(ship, edge), flow_edge])
	_check("a hole that sits less deep lets in less water, and matches the law (%.3f)" % _torricelli_litres_per_second(_hole_depth(ship, edge)),
		flow_edge < flow_middle and absf(flow_edge - _torricelli_litres_per_second(_hole_depth(ship, edge))) < 1e-3)
	ship.free()

	print("\nTEST 13: a ship that lies deeper leaks faster; a hole above the water does not leak")
	var flows := {}
	for crew_side in [-_side, 0.0, _side]:
		ship = Ship.new()
		root.add_child(ship)
		for i in 4:
			ship.sailors[i].place(Vector2(crew_side, _rows[i]))
		await _run_seconds(40.0)
		var hole = ship.add_leak(Vector2(_side, 0.0))
		flows[crew_side] = ship.leak_flow(hole) * 1000.0
		print("  hole on the right, crew at %+.1f m: heel %+.2f degrees, hole %+.3f m under the sea, %.3f litres per second" % [
			crew_side, ship.heel_degrees(), _hole_depth(ship, hole), flows[crew_side]])
		_check("matches the law worked out by hand", absf(flows[crew_side] - _torricelli_litres_per_second(_hole_depth(ship, hole))) < 1e-3)
		ship.free()
	_check("crew on the hole's side pushes it deeper: more water comes in", flows[_side] > flows[0.0] + 1.0)
	_check("crew on the other side lifts the hole out of the water: nothing comes in", flows[-_side] == 0.0)

	print("\nTEST 14: a leak adds water until it is patched")
	ship = Ship.new()
	root.add_child(ship)
	for i in 4:
		ship.sailors[i].place(Vector2(0.0, _rows[i]))
	await _run_seconds(5.0)
	ship.add_leak(Vector2(0.0, 0.0))
	var poured := 0.0
	for step in int(100.0 / dt):
		await physics_frame
		poured += ship.leak_inflow * dt
		if step % int(25.0 / dt) == 0:
			print("  %3d s after the hole appeared: %.1f litres inside, coming in at %.3f litres per second" % [
				roundi(step * dt), ship.water_volume * 1000.0, ship.leak_inflow * 1000.0])
	print("  after 100 s: %.1f litres inside, still coming in at %.3f litres per second, draft %.3f m" % [
		ship.water_volume * 1000.0, ship.leak_inflow * 1000.0, ship.draft()])
	_check("the water inside is exactly what came through the hole (%.3f vs %.3f litres)" % [
		ship.water_volume * 1000.0, poured * 1000.0], absf(ship.water_volume - poured) < 1e-4 and poured > 0.1)
	# Sailor 1 stands far from the leak and holds the button: nothing happens.
	ship.sailors[0].place(Vector2(0.0, 3.0))
	for step in 180:
		ship.patch_leaks([true, false, false, false], dt)
	_check("holding the button %.1f m away from the leak does nothing" % 3.0, ship.leaks.size() == 1)
	# Sailor 1 walks to the leak, holds for 1 second and lets go.
	ship.sailors[0].place(Vector2(0.3, 0.0))
	for step in 60:
		ship.patch_leaks([true, false, false, false], dt)
	var halfway: float = ship.leaks[0].patch_seconds
	ship.patch_leaks([false, false, false, false], dt)
	_check("holding for %.1f s is not enough, and letting go starts over (progress back to %.1f s)" % [
		halfway, ship.leaks[0].patch_seconds], ship.leaks.size() == 1 and ship.leaks[0].patch_seconds == 0.0)
	var held := 0.0
	while ship.leaks.size() > 0 and held < 10.0:
		ship.patch_leaks([true, false, false, false], dt)
		held += dt
	_check("holding for %.2f s patches the leak (set to %.1f s)" % [held, Tuning.LEAK_PATCH_SECONDS],
		ship.leaks.size() == 0 and absf(held - Tuning.LEAK_PATCH_SECONDS) < 0.05)
	var before: float = ship.water_volume
	await _run_seconds(60.0)
	_check("after patching no more water comes in (%.3f litres per second, %.1f litres stay inside)" % [
		ship.leak_inflow * 1000.0, ship.water_volume * 1000.0],
		ship.leak_inflow == 0.0 and ship.water_volume == before)
	_check("the ship floats in balance again: water pushed aside %.3f kg vs total mass %.3f kg" % [
		ship.displaced_water_mass, ship.total_mass()],
		absf(ship.displaced_water_mass - ship.total_mass()) < MASS_TOLERANCE_KG)
	ship.free()

	print("\nTEST 15: in the game, leaks appear by themselves at reachable spots")
	var game = Main.instantiate()
	root.add_child(game)
	await physics_frame
	_check("the game starts without leaks", game.ship.leaks.size() == 0)
	await _run_seconds(Tuning.LEAK_SPAWN_SECONDS + 0.5)
	_check("after %.0f s there is %d leak; readout says '%s'" % [
		Tuning.LEAK_SPAWN_SECONDS, game.ship.leaks.size(), game.leak_text()], game.ship.leaks.size() == 1)
	var limit := Sailor.walk_limit()
	var reachable := true
	for i in 200:
		var leak = game.spawn_leak()
		if absf(leak.deck_position.x) > limit.x or absf(leak.deck_position.y) > limit.y:
			reachable = false
		if game.ship.leaks.size() > Tuning.LEAK_MAX_COUNT:
			game.ship.leaks.erase(leak)
			leak.free()
	_check("200 random leaks all lie where a sailor can walk", reachable)
	await _run_seconds(Tuning.LEAK_SPAWN_SECONDS + 0.5)
	_check("no new leak appears while %d are open (now %d)" % [Tuning.LEAK_MAX_COUNT, game.ship.leaks.size()],
		game.ship.leaks.size() == Tuning.LEAK_MAX_COUNT)
	game.free()


## Builds a fresh ship, puts sailor i at sideways spot spots[i], and runs the
## real physics until the ship lies still. Returns the numbers at rest.
func _settle(spots: Array, water_m3 := 0.0, water_can_flow := true) -> Dictionary:
	var ship: RigidBody3D = Ship.new()
	ship.water_can_flow = water_can_flow
	ship.add_water(water_m3)
	root.add_child(ship)
	for i in ship.sailors.size():
		ship.sailors[i].place(Vector2(spots[i], _rows[i]))
	for step in int(SETTLE_SECONDS * Engine.physics_ticks_per_second):
		await physics_frame
	var speed: float = maxf(ship.linear_velocity.length(), ship.angular_velocity.length())
	var result := {
		"heel": ship.heel_degrees(), "pitch": ship.pitch_degrees(), "draft": ship.draft(), "freeboard": ship.freeboard(),
		"displaced": ship.displaced_water_mass, "total": ship.total_mass(),
		"water": ship.water_volume, "water_side": ship.water_center_local.x,
		"surface_tilt": _surface_height_spread(ship),
	}
	ship.free()
	_check("ship lies still after %.0f s (remaining speed %.7f)" % [SETTLE_SECONDS, speed], speed < STILL_SPEED)
	return result


## Height difference (m) between the highest and lowest point of the inside
## water surface as drawn on screen. 0 means perfectly level.
func _surface_height_spread(ship: RigidBody3D) -> float:
	var low := INF
	var high := -INF
	for point in ship.water_surface_outline():
		var y: float = (ship.global_transform * point).y
		low = minf(low, y)
		high = maxf(high, y)
	return high - low if high >= low else 0.0


func _report(r: Dictionary) -> void:
	print("  heel %+.6f degrees, pitch %+.6f degrees, draft %.4f m, displaced water %.3f kg" % [
		r.heel, r.pitch, r.draft, r.displaced])


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
