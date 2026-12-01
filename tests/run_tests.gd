extends SceneTree
## Headless physics tests. Run with ./run_tests.sh
## Each test builds the real ship, puts the sailors somewhere, lets the real
## physics run until the ship lies still, and then checks the numbers.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")
const Sailor = preload("res://scripts/sailor.gd")
const HullShape = preload("res://scripts/hull_shape.gd")
const Leak = preload("res://scripts/leak.gd")
const Laws = preload("res://scripts/physics_laws.gd")
const Barrel = preload("res://scripts/barrel.gd")
const Jesus = preload("res://scripts/jesus.gd")
const Storm = preload("res://scripts/storm.gd")
const Hud = preload("res://scripts/hud.gd")
const GameAudio = preload("res://scripts/audio.gd")
const Main_script = preload("res://scripts/main.gd")
const Main = preload("res://scenes/main.tscn")
const InsideWaterView = preload("res://scripts/inside_water_view.gd")
const Models = preload("res://scripts/models.gd")

const SETTLE_SECONDS := 240.0    # every case may run this long; it stops as soon as the ship lies still
const STILL_SPEED := 1e-5        # m/s and rad/s: below this the ship counts as lying still
const MASS_TOLERANCE_KG := 0.05
const ANGLE_TOLERANCE_DEG := 0.001
const CREW_FLOAT_TOLERANCE := 0.01   # a ship riding on waves pushes aside its own weight on average, within this share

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
	Main_script.remembered_crew = 0
	var main = _new_game()
	await physics_frame
	_check("the scene has a ship with 4 sailors, %d barrels and Jesus" % Tuning.BARREL_HOMES.size(), main.ship.sailors.size() == 4
		and main.ship.cargo.size() == Tuning.BARREL_HOMES.size() + 1)
	var seen := []
	for i in 5:
		seen.append(main.keyboard_sailor + 1)
		main.switch_keyboard_sailor()
	_check("keyboard sailor goes %s" % str(seen), seen == [1, 2, 3, 4, 1])
	print("  details readout (F1):\n    " + main.details_text().replace("\n", "\n    "))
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
		_check("no water lost, and at most a splash came over the edge while the ship settled (%.1f litres)" % (result.water * 1000.0 - litres),
			result.water * 1000.0 >= litres - 0.01 and result.water * 1000.0 < litres + 10.0)
		last_heel = result.heel
		last_freeboard = result.freeboard

	print("\nTEST 11: the hull cannot hold more than brim-full, and the water bar follows the water")
	var tub: RigidBody3D = Ship.new()
	root.add_child(tub)
	_check("dry ship: water gauge at %.2f" % tub.water_danger(), tub.water_danger() == 0.0)
	tub.add_water(tub.sink_volume() * 0.25)
	_check("a quarter of the sinking amount: gauge at %.2f, bar text '%s'" % [tub.water_danger(),
		Hud.bar_text(tub.water_danger(), tub.water_volume * 1000.0)], is_equal_approx(tub.water_danger(), 0.25))
	tub.add_water(1000.0)
	_check("after pouring in far too much: %.3f m3 inside, capacity %.3f m3, gauge at %.2f" % [
		tub.water_volume, tub.water_capacity(), tub.water_danger()],
		is_equal_approx(tub.water_volume, tub.water_capacity()) and tub.water_danger() == 1.0)
	tub.add_water(-1000.0)
	_check("after taking out far too much: %.3f m3 inside" % tub.water_volume, tub.water_volume == 0.0)
	tub.free()

	await _leak_tests()
	await _water_tests()
	await _wave_tests()
	await _barrel_tests()
	await _game_tests()
	await _crew_tests()
	await _fish_tests()
	await _look_tests()
	_export_tests()
	await _handling_tests()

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
	var game = _new_game()
	await physics_frame
	_check("the game starts without leaks", game.ship.leaks.size() == 0)
	await _run_seconds(Tuning.FIRST_LEAK_SECONDS + 0.5)
	_check("after %.0f s there is %d leak, letting in %.1f litres per second" % [
		Tuning.FIRST_LEAK_SECONDS, game.ship.leaks.size(), game.ship.leak_inflow * 1000.0],
		game.ship.leaks.size() == 1)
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
	game.ship.water_volume = 0.0
	await _run_seconds(Storm.leak_interval(1) + 0.5)
	_check("no new leak appears while %d are open (now %d)" % [Tuning.LEAK_MAX_COUNT, game.ship.leaks.size()],
		game.ship.leaks.size() == Tuning.LEAK_MAX_COUNT)
	game.free()


## A game for tests: no sound, the same every time, and nobody at the controls
## (bots off), unless the test says otherwise.
func _new_game(bots := false, game_seed := 7):
	var game = Main.instantiate()
	game.sound_enabled = false
	game.skip_intro = true
	game.random_seed = game_seed
	game.all_bots = bots
	game.bots_enabled = bots
	root.add_child(game)
	return game


func _water_tests() -> void:
	print("\nTEST 16: bailing takes out more water where it is deeper, up to a full bucket (%.0f litres)" % (
		Tuning.BUCKET_VOLUME * 1000.0))
	var ship: RigidBody3D = Ship.new()
	root.add_child(ship)
	for i in 4:
		ship.sailors[i].place(Vector2(_side, _rows[i]))
	ship.add_water(2.5)
	await _run_seconds(40.0)
	var low_side := Vector2(_side, 0.0)
	var middle := Vector2(0.0, 0.0)
	var high_side := Vector2(-_side, 0.0)
	var results := {}
	for spot in [low_side, middle, high_side]:
		var depth: float = ship.water_depth_at(spot)
		var before: float = ship.water_volume
		var scoop: float = ship.bail(spot)
		results[spot] = scoop
		var by_hand: float = clampf(Tuning.BUCKET_OPENING_AREA * depth, 0.0, Tuning.BUCKET_VOLUME)
		print("  ship heels %+.1f degrees; at %+.1f m from the middle the water is %.3f m deep: one scoop takes %.2f litres" % [
			ship.heel_degrees(), spot.x, depth, scoop * 1000.0])
		_check("matches bucket opening x depth, at most a full bucket (%.2f litres), and that much left the ship" % (by_hand * 1000.0),
			absf(scoop - by_hand) < 1e-6 and absf(before - ship.water_volume - scoop) < 1e-6)
	_check("deep water on the low side gives a full bucket", is_equal_approx(results[low_side], Tuning.BUCKET_VOLUME))
	_check("shallower water gives less", results[middle] < results[low_side])
	_check("no water where the sailor stands: nothing to bail", results[high_side] == 0.0)
	ship.free()

	print("\nTEST 17: water pours in over the edge when the edge is under the sea, and a ship that is too heavy sinks")
	ship = Ship.new()
	root.add_child(ship)
	ship.position.y = -HullShape.top_y() - 0.1
	# By hand: add up the weir equation along both sides in fine steps. The edge
	# sweeps up towards bow and stern, so only the middle part is under water.
	var by_formula := 0.0
	var wet_length := 0.0
	var fine := 0.001
	var z := -HullShape.inner_half_length()
	while z < HullShape.inner_half_length():
		var under: float = 0.1 - (HullShape.top_y_at(z) - HullShape.top_y())
		if under > 0.0:
			by_formula += 2.0 * fine * Tuning.RIM_FLOW_COEFFICIENT * (2.0 / 3.0) * sqrt(2.0 * Tuning.GRAVITY) * pow(under, 1.5)
			wet_length += 2.0 * fine
		z += fine
	_check("middle of the edge held 0.10 m under the sea: %.1f litres per second pour in over the %.1f m of edge that is under (weir equation by hand: %.1f)" % [
		ship.rim_flow() * 1000.0, wet_length, by_formula * 1000.0], absf(ship.rim_flow() - by_formula) < 0.04 * by_formula)
	ship.position.y = -HullShape.top_y() + 0.1
	_check("edge 0.10 m above the sea: nothing pours in (%.1f litres per second)" % (ship.rim_flow() * 1000.0),
		ship.rim_flow() == 0.0)
	ship.free()
	for share in [0.6, 1.05]:
		ship = Ship.new()
		root.add_child(ship)
		ship.add_water(ship.sink_volume() * share)
		var carried: float = ship.total_mass()
		await _run_seconds(30.0)
		print("  %.0f%% of the sinking amount inside: %.0f kg in all, the whole hull can push aside %.0f kg; after 30 s the edge is %+.2f m from the sea" % [
			share * 100.0, carried, ship.dry_mass() + ship.sink_volume() * Tuning.WATER_DENSITY, ship.freeboard()])
		_check("the ship %s" % ("stays afloat" if share < 1.0 else "goes down"), ship.is_sunk() == (share > 1.0))
		ship.free()


func _wave_tests() -> void:
	print("\nTEST 18: waves from the side roll the ship and come over the edge; waves on the bow bring in far less")
	var period := TAU / Laws.wave_angular_speed(Tuning.WAVE_LENGTH, Tuning.GRAVITY)
	_check("a %.0f m long wave passes every %.2f s (deep-water wave law by hand: %.2f s)" % [Tuning.WAVE_LENGTH, period,
		sqrt(TAU * Tuning.WAVE_LENGTH / Tuning.GRAVITY)], absf(period - sqrt(TAU * Tuning.WAVE_LENGTH / Tuning.GRAVITY)) < 1e-6)
	var taken := {}
	var rolled := {}
	for turned in [0.0, 90.0]:
		var ship: RigidBody3D = Ship.new()
		ship.rotation.y = deg_to_rad(turned)
		ship.add_water(4.0)
		root.add_child(ship)
		ship.sea.amplitude = 0.4
		var most_heel := 0.0
		var most_pitch := 0.0
		var seconds := 0.0
		while seconds < 20.0 and not ship.is_sunk():
			await physics_frame
			seconds += 1.0 / Engine.physics_ticks_per_second
			most_heel = maxf(most_heel, absf(ship.heel_degrees()))
			most_pitch = maxf(most_pitch, absf(ship.pitch_degrees()))
		taken[turned] = ship.water_volume - 4.0
		rolled[turned] = most_heel
		print("  0.8 m high waves, 4000 litres already inside, %s: rolls up to %.1f degrees, pitches up to %.1f degrees, takes in %.0f litres in %.0f s%s" % [
			"bow into the waves" if turned == 0.0 else "sideways to the waves", most_heel, most_pitch,
			taken[turned] * 1000.0, seconds, ", SINKS" if ship.is_sunk() else ""])
		ship.free()
	_check("sideways the ship rolls far more", rolled[90.0] > rolled[0.0] + 10.0)
	_check("sideways far more water comes in", taken[90.0] > taken[0.0] + 0.5)

	print("\nTEST 19: waves turn the ship sideways unless someone steers")
	for steering in [false, true]:
		var ship: RigidBody3D = Ship.new()
		ship.rotation.y = deg_to_rad(20.0)
		root.add_child(ship)
		ship.sea.amplitude = 0.3
		for step in int(40.0 * Engine.physics_ticks_per_second):
			if steering:
				ship.steer_input = clampf(Tuning.BOT_STEER_GAIN * ship.heading_error()
					+ Tuning.BOT_STEER_EASING * ship.angular_velocity.y, -1.0, 1.0)
			await physics_frame
		var off := absf(rad_to_deg(ship.heading_error()))
		if steering:
			_check("with a sailor steering, a bow 20 degrees off the waves is brought back to %.1f degrees off" % off, off < 8.0)
		else:
			_check("left alone for 40 s, a bow 20 degrees off the waves swings to %.1f degrees off (sideways is 90)" % off, off > 35.0)
		ship.free()


func _barrel_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 20: the loose barrel rolls to the low side and makes the lean worse; pushed home it stays")
	var ship: RigidBody3D = Ship.new()
	root.add_child(ship)
	var barrel = Barrel.new()
	barrel.setup(Vector2(0.0, -1.85))
	ship.add_cargo(barrel)
	for i in 4:
		ship.sailors[i].place(Vector2(_side, _rows[i]))
	await _run_seconds(40.0)
	var heel_before: float = ship.heel_degrees()
	_check("chocked at home it does not move while the ship leans %.1f degrees" % heel_before,
		barrel.deck_position == barrel.home and not barrel.loose)
	barrel.loose = true
	barrel.step(dt, ship.global_transform.basis, [])
	var by_hand := (2.0 / 3.0) * Tuning.GRAVITY * sin(deg_to_rad(heel_before)) \
		- Tuning.BARREL_ROLLING_RESISTANCE * Tuning.GRAVITY * cos(deg_to_rad(heel_before))
	_check("broken loose, it speeds up downhill at %.3f m/s2 (rolling cylinder on a %.1f degree slope, by hand: %.3f)" % [
		barrel.velocity.x / dt, heel_before, by_hand], absf(barrel.velocity.x / dt - by_hand) < 0.01)
	for step in int(30.0 / dt):
		barrel.step(dt, ship.global_transform.basis, [])
		await physics_frame
	_check("after 30 s it lies %.2f m to the low side and the lean has grown from %.1f to %.1f degrees" % [
		barrel.deck_position.x, heel_before, ship.heel_degrees()],
		barrel.deck_position.x > 0.3 and ship.heel_degrees() > heel_before + 0.5)
	var pushing := 0.0
	while barrel.loose and pushing < 60.0:
		var push: Vector2 = (barrel.home - barrel.deck_position).normalized()
		barrel.step(dt, ship.global_transform.basis, [push])
		pushing += dt
	_check("a sailor pushing it towards home has it chocked again after %.1f s" % pushing,
		not barrel.loose and barrel.deck_position == barrel.home)
	ship.free()


func _game_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 21: the storm grows in clear steps")
	var table := ""
	for level in [1, 5, 10, Tuning.STORM_MAX_LEVEL]:
		table += "\n    level %2d from %3.0f s: waves %.2f m high, a new leak every %.1f s" % [level,
			(level - 1) * Tuning.STORM_STEP_SECONDS, Storm.wave_amplitude(level) * 2.0, Storm.leak_interval(level)]
	print("  storm levels:" + table)
	_check("level 1 at the start, level 2 after %.0f s, never above %d" % [Tuning.STORM_STEP_SECONDS, Tuning.STORM_MAX_LEVEL],
		Storm.level_at(0.0) == 1 and Storm.level_at(Tuning.STORM_STEP_SECONDS - 0.1) == 1
		and Storm.level_at(Tuning.STORM_STEP_SECONDS) == 2 and Storm.level_at(99999.0) == Tuning.STORM_MAX_LEVEL)
	_check("every level has higher waves and faster leaks than the one before",
		Storm.wave_amplitude(6) > Storm.wave_amplitude(5) and Storm.leak_interval(6) < Storm.leak_interval(5))

	print("\nTEST 22: waking Jesus takes %.0f s of holding the button next to him, and calms the storm" % Tuning.JESUS_WAKE_SECONDS)
	var game = _new_game()
	await _run_seconds(Tuning.FIRST_LEAK_SECONDS + 1.0)
	for step in 60:
		game.jesus.wake_step(true, dt)
	_check("holding for 1 s does not wake him", game.jesus.asleep)
	game.jesus.wake_step(false, dt)
	_check("letting go starts over (progress back to %.1f s)" % game.jesus.wake_seconds, game.jesus.wake_seconds == 0.0)
	var held := 0.0
	while game.jesus.asleep and held < 10.0:
		if game.jesus.wake_step(true, dt):
			game.wake_jesus()
		held += dt
	_check("holding for %.2f s wakes him" % held, not game.jesus.asleep and absf(held - Tuning.JESUS_WAKE_SECONDS) < 0.05)
	var tried: float = game.play_seconds
	_check("open leaks are gone at once (%d open)" % game.ship.leaks.size(), game.ship.leaks.size() == 0)
	await _run_seconds(Tuning.CALM_SECONDS + 1.0)
	_check("after %.0f s the sea is flat (waves %.2f m)" % [Tuning.CALM_SECONDS, game.ship.sea.amplitude * 2.0],
		game.ship.sea.amplitude == 0.0)
	_check("the game has ended calm, and the clock stopped at the moment he woke (%.1f s)" % game.play_seconds,
		game.state == game.State.ENDED and game.ended_by == "calm" and game.play_seconds == tried)
	print("  ending text:\n    " + game.hud.ending_text().replace("\n", "\n    "))
	_check("the ending says how long the crew tried", game.hud.ending_text().contains(Hud.time_text(tried)))
	game.free()

	print("\nTEST 23: a ship that fills up goes down, and the game ends gently")
	game = _new_game()
	await physics_frame
	game.ship.add_water(game.ship.sink_volume() * 1.05)
	var waited := 0.0
	while game.state == game.State.PLAYING and waited < 60.0:
		await physics_frame
		waited += dt
	_check("the ship counts as sunk after %.1f s" % waited, game.ended_by == "sunk")
	await _run_seconds(Tuning.SINK_END_SECONDS + 0.5)
	_check("the game has ended", game.state == game.State.ENDED)
	print("  ending text:\n    " + game.hud.ending_text().replace("\n", "\n    "))
	game.free()

	print("\nTEST 24: the warnings follow the danger")
	_check("red flash: off at danger %.2f, half strength at %.2f, full at 1.00" % [Tuning.DANGER_FLASH_FROM,
		(1.0 + Tuning.DANGER_FLASH_FROM) * 0.5], Hud.flash_strength(Tuning.DANGER_FLASH_FROM) == 0.0
		and is_equal_approx(Hud.flash_strength((1.0 + Tuning.DANGER_FLASH_FROM) * 0.5), 0.5) and Hud.flash_strength(1.0) == 1.0)
	var quiet_mix: Dictionary = GameAudio.music_levels(false, 0.1)
	var loud_mix: Dictionary = GameAudio.music_levels(false, 0.9)
	var calm_mix: Dictionary = GameAudio.music_levels(true, 0.0)
	_check("soundtrack: the driving layer is at %.0f%% when things are fine and %.0f%% near the end; the tempo never changes" % [
		quiet_mix["music_storm_high"] * 100.0, loud_mix["music_storm_high"] * 100.0],
		quiet_mix["music_storm_high"] == 0.0 and loud_mix["music_storm_high"] == 1.0 and quiet_mix["music_storm"] == 1.0)
	_check("on the start screen and after the calm only the gentle layer plays",
		calm_mix["music_calm"] == 1.0 and calm_mix["music_storm"] == 0.0 and calm_mix["music_storm_high"] == 0.0)
	var sounds = GameAudio.new()
	root.add_child(sounds)
	var missing := []
	for sound in GameAudio.LOOPS + ["thunder1", "thunder2", "thunder3", "wave_crash", "splash", "splash_big", "hammer",
			"patch_done", "creak", "thud", "sinking", "calm_chord", "level_drum"]:
		if not sounds.has_sound(sound) and not GameAudio.OPTIONAL.has(sound):
			missing.append(sound)
	var lines: Array = Tuning.SHOUTS_LOW + Tuning.SHOUTS_HIGH + [Tuning.TEXT_CALL_STEER, Tuning.TEXT_OVERBOARD,
		Tuning.TEXT_KNOCKED, Tuning.TEXT_SLIPPING, Tuning.TEXT_SAIL_SHOUT]
	for who in 4:
		for line in lines:
			if not sounds.has_sound("voice%d_%s" % [who + 1, GameAudio.line_name(line)]):
				missing.append("voice%d: %s" % [who + 1, line])
	if not sounds.has_sound("voice_peace"):
		missing.append("voice_peace")
	_check("every line a sailor can shout has a spoken version in each of the four voices (%d lines x 4), and Jesus has his" % lines.size(),
		missing.is_empty() and GameAudio.line_name("We're sinking!") == "we_re_sinking")
	_check("all sound files are there and load (missing: %s)" % str(missing), missing.is_empty())
	sounds.free()
	var sleeper = Jesus.new()
	sleeper.setup()
	var moods := []
	for amount in [0.0, 0.3, 0.6, 0.9]:
		sleeper.set_restless(amount)
		moods.append(sleeper.mood_text())
	print("  Jesus meter at danger 0.0 / 0.3 / 0.6 / 0.9:\n    " + "\n    ".join(moods))
	_check("the Jesus meter shows four different moods", moods[0] != moods[1] and moods[1] != moods[2] and moods[2] != moods[3])
	sleeper.free()
	var calm_ship: RigidBody3D = Ship.new()
	calm_ship.rotation.y = PI * 0.5
	root.add_child(calm_ship)
	await _run_seconds(5.0)
	var calm_danger: float = calm_ship.danger()
	calm_ship.sea.amplitude = 0.55
	await _run_seconds(10.0)
	_check("edge gauge, ship sideways to the waves: %.2f on flat water, %.2f in 1.1 m waves (the edge came within %.2f m of the water)" % [
		calm_danger, calm_ship.edge_danger(), calm_ship.edge_margin()], calm_danger == 0.0 and calm_ship.edge_danger() > 0.1)
	calm_ship.free()

	print("\nTEST 25: bots fill the empty seats and work on the ship")
	game = _new_game(true)
	await _run_seconds(Tuning.FIRST_LEAK_SECONDS + Storm.leak_interval(1) + 12.0)
	_check("bot-only game after %.0f s: %d leaks appeared, %d still open" % [game.play_seconds, game.leaks_spawned,
		game.ship.leaks.size()], game.leaks_spawned >= 2 and game.ship.leaks.size() < game.leaks_spawned)
	var closest := INF
	for i in 4:
		for j in range(i + 1, 4):
			closest = minf(closest, game.ship.sailors[i].deck_position.distance_to(game.ship.sailors[j].deck_position))
	_check("sailors are solid: the two closest stand %.2f m apart" % closest, closest >= 2.0 * Tuning.SAILOR_BODY_RADIUS - 0.01)
	game.loosen_barrel()
	var chase := 0.0
	while game.barrel.loose and chase < 60.0:
		await physics_frame
		chase += dt
	_check("a bot pushed the loose barrel back home, after %.0f s" % chase, not game.barrel.loose)
	game.ship.sea.shift_wind(50.0)
	game.ship.sea.direction = game.ship.sea.target_direction
	await _run_seconds(30.0)
	_check("a bot took the wheel: after the waves swung 50 degrees the bow is now %.0f degrees off" % absf(rad_to_deg(game.ship.heading_error())),
		absf(rad_to_deg(game.ship.heading_error())) < 20.0)
	game.free()

	print("\nTEST 26: you can see what a sailor is doing, and bots do not push a player aside")
	game = _new_game(true)
	var seen := {}
	game.ship.rotation.y = deg_to_rad(40.0)
	for step in int(60.0 / dt):
		await physics_frame
		if step == int(20.0 / dt):
			game.ship.add_water(1.5)
		for sailor in game.ship.sailors:
			var text: String = sailor.activity_text()
			if text != "":
				seen[text.rstrip("0123456789.% ").split(" ")[0]] = text
	print("  texts seen above the bots' heads in one minute, for example: " + ", ".join(seen.values()))
	_check("patching shows its progress", seen.has("Patching"))
	_check("bailing shows how fast the water goes", seen.has("Bailing"))
	_check("steering shows at the wheel", seen.has("Steering") or seen.has("<<"))
	game.free()
	game = _new_game()
	game.all_bots = false
	game.bots_enabled = true
	await physics_frame
	var player = game.ship.sailors[game.keyboard_sailor]
	var bot_a = game.ship.sailors[1]
	var bot_b = game.ship.sailors[2]
	player.place(Vector2(0.0, 0.0))
	bot_a.place(Vector2(0.2, 0.0))
	bot_b.place(Vector2(0.4, 2.0))
	game.ship.sailors[3].place(Vector2(0.0, 2.0))
	game._keep_sailors_apart()
	_check("a bot standing in the player's space steps aside: player stays at %.2f m, bot moves to %.2f m" % [
		player.deck_position.x, bot_a.deck_position.x],
		player.deck_position == Vector2(0.0, 0.0) and is_equal_approx(bot_a.deck_position.x, 2.0 * Tuning.SAILOR_BODY_RADIUS))
	_check("two bots share the push: they end at %.2f and %.2f m" % [game.ship.sailors[3].deck_position.x, bot_b.deck_position.x],
		is_equal_approx(game.ship.sailors[3].deck_position.x, -0.1) and is_equal_approx(bot_b.deck_position.x, 0.5))
	var hole = game.ship.add_leak(Vector2(0.3, -1.0))
	player.place(Vector2(0.0, -1.0))
	game.bots_enabled = false
	await physics_frame
	_check("a player next to a leak who is not patching sees the hint '%s'" % player.activity_text(),
		player.activity_text() == Tuning.TEXT_HINT_PATCH)
	game.free()

	print("\nTEST 27: sailors slip on a deck that leans too far")
	var grip_angle := rad_to_deg(atan(Tuning.DECK_GRIP))
	for lean in [10.0, 30.0]:
		var along := Vector2(Tuning.GRAVITY * sin(deg_to_rad(lean)), 0.0)
		var pressing := Tuning.GRAVITY * cos(deg_to_rad(lean))
		var slip: float = Laws.sliding_acceleration(along, pressing, Tuning.DECK_GRIP, Vector2.ZERO).x
		var by_hand := maxf(0.0, Tuning.GRAVITY * (sin(deg_to_rad(lean)) - Tuning.DECK_GRIP * cos(deg_to_rad(lean))))
		_check("deck leaning %.0f degrees (feet grip up to %.1f): a sailor speeds up downhill at %.3f m/s2 (friction law by hand: %.3f)" % [
			lean, grip_angle, slip, by_hand], absf(slip - by_hand) < 1e-6 and (slip > 0.0) == (lean > grip_angle))
	game = _new_game()
	await physics_frame
	var slider = game.ship.sailors[0]
	slider.place(Vector2(0.0, 0.0))
	for step in 60:
		game._slide_step(slider, Vector3(Tuning.GRAVITY * sin(deg_to_rad(10.0)), 0.0, Tuning.GRAVITY * cos(deg_to_rad(10.0))), dt)
	_check("in the game, one second on a deck leaning 10 degrees: the sailor has not moved (%.2f m)" % slider.deck_position.x,
		slider.deck_position.x == 0.0)
	for step in 60:
		game._slide_step(slider, Vector3(Tuning.GRAVITY * sin(deg_to_rad(30.0)), 0.0, Tuning.GRAVITY * cos(deg_to_rad(30.0))), dt)
	_check("one second on a deck leaning 30 degrees: the sailor slid %.2f m to the low side and shouts '%s'" % [
		slider.deck_position.x, Tuning.TEXT_SLIPPING], slider.deck_position.x > 0.5)
	for step in 120:
		game._slide_step(slider, Vector3(0.0, 0.0, Tuning.GRAVITY), dt)
	_check("on a level deck again the slide stops (speed %.2f m/s)" % slider.slide_velocity.length(),
		slider.slide_velocity == Vector2.ZERO)

	print("\nTEST 28: the barrel knocks sailors over, tapping bails faster, leaks spout")
	var victim = game.ship.sailors[1]
	victim.place(game.barrel.deck_position + Vector2(0.3, 0.0))
	game.barrel.loose = true
	game.barrel.velocity = Vector2(2.0, 0.0)
	await physics_frame
	_check("a barrel rolling at 2 m/s into a standing sailor knocks them over for %.1f s; above their head: '%s'" % [
		victim.knocked_left, victim.activity_text()], victim.knocked_left > 0.0 and victim.activity_text() == Tuning.TEXT_KNOCKED)
	game.free()
	_check("holding the button: next scoop after %.1f s; tapping it: already after %.1f s" % [
		Tuning.BAIL_SCOOP_SECONDS, Tuning.BAIL_TAP_SECONDS],
		Main_script.scoop_allowed(Tuning.BAIL_SCOOP_SECONDS, false)
		and not Main_script.scoop_allowed(Tuning.BAIL_TAP_SECONDS, false)
		and Main_script.scoop_allowed(Tuning.BAIL_TAP_SECONDS, true)
		and not Main_script.scoop_allowed(Tuning.BAIL_TAP_SECONDS * 0.5, true))
	var spouter: RigidBody3D = Ship.new()
	root.add_child(spouter)
	await _run_seconds(10.0)
	var deep_hole = spouter.add_leak(Vector2(0.0, 0.0))
	var shallow_hole = spouter.add_leak(Vector2(_side, 0.0))
	var deep_depth := _hole_depth(spouter, deep_hole)
	await physics_frame
	_check("a hole %.3f m under the sea spouts %.3f m high; a shallower hole spouts %.3f m" % [
		deep_depth, deep_hole.jet_height, shallow_hole.jet_height],
		absf(deep_hole.jet_height - deep_depth) < 0.01 and shallow_hole.jet_height < deep_hole.jet_height
		and shallow_hole.jet_height > 0.0)
	spouter.free()

	print("\nTEST 30: the wheel is for players, leaks go faster together, bailing goes as fast as you tap")
	game = _new_game()
	game.bots_enabled = true
	await physics_frame
	game.ship.sea.shift_wind(50.0)
	game.ship.sea.direction = game.ship.sea.target_direction
	var most_steer := 0.0
	var calls := 0
	for step in int(12.0 / dt):
		await physics_frame
		most_steer = maxf(most_steer, absf(game.ship.steer_input))
		for i in range(1, 4):
			if game.ship.sailors[i].shout_text() == Tuning.TEXT_CALL_STEER:
				calls += 1
	_check("with a player in the game, bots leave the wheel alone for 12 s although the bow is %.0f degrees off (most steering by anyone: %.1f)" % [
		absf(rad_to_deg(game.ship.heading_error())), most_steer], most_steer == 0.0 and absf(rad_to_deg(game.ship.heading_error())) > 40.0)
	_check("instead a bot calls out '%s'" % Tuning.TEXT_CALL_STEER, calls > 0)
	game.free()
	var yard: RigidBody3D = Ship.new()
	root.add_child(yard)
	var times := {}
	for crew in [1, 2, 3]:
		yard.add_leak(Vector2(0.0, 0.0))
		for i in 4:
			yard.sailors[i].place(Vector2(0.3 * (i - 1), 0.0) if i < crew else Vector2(0.0, 3.0))
		var took := 0.0
		while yard.leaks.size() > 0 and took < 10.0:
			yard.patch_leaks([true, true, true, false], dt)
			took += dt
		times[crew] = took
	_check("one sailor patches a leak in %.2f s, two together in %.2f s, three in %.2f s" % [times[1], times[2], times[3]],
		absf(times[2] - times[1] / 2.0) < 0.05 and absf(times[3] - times[1] / 3.0) < 0.05)
	yard.free()
	var scoops := {}
	for gap in [1.0, 0.5, 0.25, 0.1, 0.05]:
		var count := 0
		var since := 99.0
		var clock := 0.0
		var next_press := 0.0
		for step in int(10.0 / dt):
			var pressed := clock >= next_press
			if pressed:
				next_press += gap
			if Main_script.scoop_allowed(since, pressed):
				count += 1
				since = 0.0
			since += dt
			clock += dt
		scoops[gap] = count
	print("  scoops in 10 s when hitting the button every 1.0 / 0.5 / 0.25 / 0.1 / 0.05 s: %d / %d / %d / %d / %d (holding it down: 10)" % [
		scoops[1.0], scoops[0.5], scoops[0.25], scoops[0.1], scoops[0.05]])
	_check("the faster you hit the button the more scoops, up to %.0f a second" % (1.0 / Tuning.BAIL_TAP_SECONDS),
		scoops[0.5] > scoops[1.0] and scoops[0.25] > scoops[0.5] and scoops[0.1] > scoops[0.25]
		and scoops[0.05] <= int(10.0 / Tuning.BAIL_TAP_SECONDS) + 1)
	game = _new_game()
	await physics_frame
	var bailer = game.ship.sailors[0]
	for i in 5:
		bailer.count_scoop(Tuning.BUCKET_VOLUME)
	_check("five full scoops within a second read as %.0f litres a second" % (bailer.bail_rate() * 1000.0),
		is_equal_approx(bailer.bail_rate(), 5.0 * Tuning.BUCKET_VOLUME))
	await _run_seconds(1.2)
	_check("a second later the readout is back to %.0f" % (bailer.bail_rate() * 1000.0), bailer.bail_rate() == 0.0)

	print("\nTEST 31: start screen and scores")
	game.stats[0]["patched"] = 3
	game.stats[1]["bailed"] = 240.0
	game.stats[2]["steered"] = 41.0
	game.stats[3]["tumbles"] = 2
	print("  scores as shown at the end:\n    " + game.score_text().replace("\n", "\n    "))
	_check("every sailor gets a line, and the best at each job gets its award",
		game.score_text().count("\n") == 3 and game.score_text().contains(Tuning.AWARD_PATCHER)
		and game.score_text().contains(Tuning.AWARD_BAILER) and game.score_text().contains(Tuning.AWARD_STEERER)
		and game.score_text().contains(Tuning.AWARD_TUMBLER))
	game.free()
	game = Main.instantiate()
	game.sound_enabled = false
	root.add_child(game)
	await _run_seconds(3.0)
	_check("a normal game opens on the start screen: after 3 s the clock is at %.1f s, no leaks, storm level %d, sail still fully out" % [
		game.play_seconds, game.storm_level], game.state == game.State.READY and game.play_seconds == 0.0
		and game.ship.leaks.size() == 0 and game.hud.is_start_shown() and game.ship.sail_out == 1.0)
	game.start_game()
	await _run_seconds(1.0)
	_check("after the start button the storm begins (clock at %.1f s)" % game.play_seconds,
		game.state == game.State.PLAYING and game.play_seconds > 0.9 and not game.hud.is_start_shown())
	game.free()

	print("\nTEST 32: the stakes: sideways to high waves the ship is lost, bow-on she lives")
	var fate := {}
	for turned in [0.0, 90.0]:
		var boat: RigidBody3D = Ship.new()
		boat.rotation.y = deg_to_rad(turned)
		root.add_child(boat)
		boat.sea.amplitude = 0.65
		var afloat := 0.0
		var worst_heel := 0.0
		while afloat < 40.0 and not boat.is_sunk():
			await physics_frame
			afloat += dt
			worst_heel = maxf(worst_heel, absf(boat.heel_degrees()))
		fate[turned] = [boat.is_sunk(), afloat, boat.water_volume * 1000.0]
		print("  a dry ship in 1.3 m waves, %s: rolls up to %.0f degrees, %s" % [
			"bow into the waves" if turned == 0.0 else "sideways to the waves", worst_heel,
			("lost after %.0f s" % afloat) if boat.is_sunk() else ("still afloat after %.0f s with %.0f litres inside" % [afloat, boat.water_volume * 1000.0])])
		boat.free()
	_check("bow into the waves she stays afloat", not fate[0.0][0])
	_check("sideways to the waves she is lost", fate[90.0][0])

	print("\nTEST 33: barrels on ropes, a solid mast, and going overboard")
	var jar = Barrel.new()
	jar.setup(Tuning.BARREL_HOMES[0], 1.0)
	root.add_child(jar)
	var held_for := 0.0
	while not jar.wear_rope(dt) and held_for < 600.0:
		held_for += dt
	_check("a freshly tied rope works loose in %.0f s of storm (set to %.0f)" % [held_for, Tuning.ROPE_WEAR_SECONDS],
		absf(held_for - Tuning.ROPE_WEAR_SECONDS) < 0.1 and jar.rope == 0.0)
	var tying := 0.0
	while jar.rope < 1.0 and tying < 60.0:
		jar.tighten(dt)
		tying += dt
	_check("a sailor pulls a slack rope tight in %.1f s" % tying, absf(tying - Tuning.ROPE_TIGHTEN_SECONDS) < 0.05)
	jar.free()
	game = _new_game()
	await physics_frame
	_check("the game has %d barrels, each at its own place, with ropes at %s" % [game.barrels.size(),
		str(Tuning.BARREL_START_ROPES)], game.barrels.size() == Tuning.BARREL_HOMES.size()
		and game.barrels[1].home != game.barrels[0].home)
	var first_loose := 0.0
	var any_loose := false
	while not any_loose and first_loose < 120.0:
		await physics_frame
		first_loose += dt
		for one in game.barrels:
			any_loose = any_loose or one.loose
	_check("left alone, the first barrel breaks loose after %.0f s" % first_loose, any_loose and first_loose > 10.0)
	var walker = game.ship.sailors[0]
	walker.place(Tuning.MAST_SPOT + Vector2(0.0, 0.8))
	for step in 120:
		walker.walk(Vector2(0.0, -1.0), dt)
		game._keep_sailors_apart()
	_check("a sailor walking straight at the mast is stopped %.2f m from its middle and does not come out the other side" % walker.deck_position.distance_to(Tuning.MAST_SPOT),
		walker.deck_position.y >= Tuning.MAST_SPOT.y and walker.deck_position.distance_to(Tuning.MAST_SPOT) >= Tuning.MAST_RADIUS + Tuning.SAILOR_BODY_RADIUS - 0.01)
	var mass_before: float = game.ship.total_mass()
	var swimmer = game.ship.sailors[1]
	swimmer.place(Vector2(Sailor.walk_limit().x - 0.01, 1.0))
	swimmer.slide_velocity = Vector2(1.0, 0.0)
	game._slide_step(swimmer, Vector3(0.0, 0.0, Tuning.GRAVITY), dt)
	_check("sliding into the hull side at 1.0 m/s: the sailor stays aboard", swimmer.is_aboard())
	swimmer.place(Vector2(Sailor.walk_limit().x - 0.01, 1.0))
	swimmer.slide_velocity = Vector2(3.0, 0.0)
	game._slide_step(swimmer, Vector3(0.0, 0.0, Tuning.GRAVITY), dt)
	_check("sliding into it at 3.0 m/s (limit %.1f): the sailor goes overboard and shouts '%s'" % [Tuning.OVERBOARD_SPEED,
		swimmer.shout_text()], not swimmer.is_aboard() and swimmer.shout_text() == Tuning.TEXT_OVERBOARD)
	_check("the ship is %.0f kg lighter while the sailor is in the water" % (mass_before - game.ship.total_mass()),
		is_equal_approx(mass_before - game.ship.total_mass(), Tuning.SAILOR_MASS))
	var alone := 0.0
	while not swimmer.is_aboard() and alone < 30.0:
		await physics_frame
		alone += dt
	_check("alone, the sailor is back aboard after %.1f s (set to %.0f)" % [alone, Tuning.OVERBOARD_SECONDS],
		swimmer.is_aboard() and absf(alone - Tuning.OVERBOARD_SECONDS) < 0.2)
	game.free()
	game = _new_game(true)
	await physics_frame
	swimmer = game.ship.sailors[1]
	swimmer.place(Vector2(Sailor.walk_limit().x, 1.0))
	swimmer.go_overboard(1.0)
	var helped := 0.0
	while not swimmer.is_aboard() and helped < 30.0:
		await physics_frame
		helped += dt
	_check("with bot shipmates coming to pull, the sailor is back aboard after %.1f s" % helped,
		swimmer.is_aboard() and helped < Tuning.OVERBOARD_SECONDS - 1.0)
	game.free()
	_check("the hull's edge is %.2f m higher at bow and stern than in the middle" % (
		HullShape.top_y_at(Tuning.HULL_LENGTH * 0.5) - HullShape.top_y()),
		is_equal_approx(HullShape.top_y_at(Tuning.HULL_LENGTH * 0.5) - HullShape.top_y(), Tuning.HULL_SHEER)
		and is_equal_approx(HullShape.top_y_at(0.0), HullShape.top_y()))

	print("\nTEST 34: the sail")
	var push: float = Laws.wind_force(Tuning.AIR_DENSITY, Tuning.SAIL_DRAG, Tuning.SAIL_AREA, 15.0)
	var push_by_hand := 0.5 * Tuning.AIR_DENSITY * Tuning.SAIL_DRAG * Tuning.SAIL_AREA * 15.0 * 15.0
	_check("the whole sail in a 15 m/s wind is pushed with %.0f newton (drag equation by hand: %.0f)" % [push, push_by_hand],
		absf(push - push_by_hand) < 0.01)
	var lean := {}
	for sail in [0.0, 1.0]:
		var rig: RigidBody3D = Ship.new()
		rig.rotation.y = PI * 0.5
		root.add_child(rig)
		rig.sail_out = sail
		rig.wind_speed = 15.0
		var most_lean := 0.0
		for step in int(40.0 / dt):
			await physics_frame
			most_lean = maxf(most_lean, absf(rig.heel_degrees()))
		lean[sail] = most_lean
		print("  flat water, ship sideways to a 15 m/s wind, sail %s: leans up to %.1f degrees; after 40 s it is driven downwind at %.2f m/s and has been turned %.0f degrees" % [
			"taken in" if sail == 0.0 else "fully out", most_lean, rig.linear_velocity.length(),
			absf(rad_to_deg(rig.rotation.y)) - 90.0])
		rig.free()
	_check("with the sail out the wind leans the ship over; with the sail in it does not", lean[1.0] > lean[0.0] + 2.0 and lean[0.0] < 0.5)
	var hauling := {}
	for hands in [1, 2]:
		var rig: RigidBody3D = Ship.new()
		root.add_child(rig)
		rig.sail_out = 1.0
		var took := 0.0
		while rig.sail_out > 0.0 and took < 60.0:
			rig.furl_sail(hands, dt)
			took += dt
		hauling[hands] = took
		rig.free()
	_check("one sailor takes the whole sail in in %.1f s, two together in %.1f s" % [hauling[1], hauling[2]],
		absf(hauling[1] - Tuning.SAIL_FURL_SECONDS) < 0.05 and absf(hauling[2] - Tuning.SAIL_FURL_SECONDS * 0.5) < 0.05)
	game = _new_game(true)
	await physics_frame
	_check("the game starts with the sail out (%.0f%% after the first moment)" % (game.ship.sail_out * 100.0), game.ship.sail_out > 0.98)
	var bots_took := 0.0
	while game.ship.sail_out > 0.0 and bots_took < 60.0:
		await physics_frame
		bots_took += dt
	_check("a bot crew has the sail in after %.0f s" % bots_took, game.ship.sail_out == 0.0)
	game.free()
	game = _new_game()
	game.bots_enabled = true
	await _run_seconds(10.0)
	_check("with a player in the game the bots leave the sail alone: after 10 s of storm it is still %.0f%% out" % (game.ship.sail_out * 100.0),
		game.ship.sail_out == 1.0)
	game._player_hauling = true
	var helper := 0.0
	while game.ship.sail_out == 1.0 and helper < 20.0:
		game._player_hauling = true
		await physics_frame
		helper += dt
	_check("once a player has started hauling, a bot comes to help (it reaches the mast and hauls after %.1f s)" % helper,
		game.ship.sail_out < 1.0)
	game.free()
	game = _new_game(true)
	await physics_frame
	game.storm_seconds = (Tuning.SAIL_LOOSE_LEVELS[0] - 1) * Tuning.STORM_STEP_SECONDS - 0.5
	await _run_seconds(1.0)
	_check("at storm level %d a gust tears the sail loose again (%.0f%% out)" % [Tuning.SAIL_LOOSE_LEVELS[0], game.ship.sail_out * 100.0],
		game.ship.sail_out > 0.4)
	game.free()

	print("\nTEST 29: the wind shifts and big waves come in sets")
	var windy: RigidBody3D = Ship.new()
	root.add_child(windy)
	windy.sea.amplitude = 0.2
	await physics_frame
	var off_before: float = rad_to_deg(windy.heading_error())
	windy.sea.shift_wind(40.0)
	await _run_seconds(1.0)
	var off_soon: float = absf(rad_to_deg(windy.heading_error()))
	windy.free()
	windy = Ship.new()
	root.add_child(windy)
	windy.sea.shift_wind(40.0)
	windy.sea.advance(40.0 / Tuning.WIND_TURN_DEGREES_PER_SECOND + 1.0)
	await physics_frame
	_check("bow into the waves (%.0f degrees off); the wind shifts 40 degrees: after 1 s the waves have swung %.0f degrees, in the end %.0f" % [
		off_before, off_soon, absf(rad_to_deg(windy.sea.direction.angle_to(Tuning.WAVE_DIRECTION)))],
		absf(off_before) < 0.5 and off_soon > 5.0 and off_soon < 12.0
		and absf(absf(rad_to_deg(windy.sea.direction.angle_to(Tuning.WAVE_DIRECTION))) - 40.0) < 0.5)
	windy.free()
	game = _new_game()
	await _run_seconds(1.0)
	var before_set: float = game.ship.sea.amplitude
	game.start_big_waves()
	await _run_seconds(3.0)
	var during_set: float = game.ship.sea.amplitude
	await _run_seconds(Tuning.BIG_WAVE_SECONDS)
	_check("a set of big waves: wave height goes from %.2f m to %.2f m and back to %.2f m" % [
		before_set * 2.0, during_set * 2.0, game.ship.sea.amplitude * 2.0],
		during_set > before_set + Tuning.BIG_WAVE_EXTRA * 0.9 and game.ship.sea.amplitude < before_set + 0.05)
	game.free()


## A game that begins on the start screen, as for real players.
func _new_start_screen():
	var game = Main.instantiate()
	game.sound_enabled = false
	game.random_seed = 7
	root.add_child(game)
	return game


func _crew_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 35: the players choose how many disciples are in the boat, and how many the computer plays")
	Main_script.remembered_crew = 0
	var game = _new_start_screen()
	await physics_frame
	_check("nothing chosen, no controller: %d disciples, %d played by the computer, as before" % [game.crew_size, game.bot_count],
		game.crew_size == 4 and game.bot_count == 3 and game.ship.sailors.size() == 4)
	var sizes := []
	var masses := []
	for crew in [1, 2, 3, 4]:
		game.choose_crew(crew, 0)
		await physics_frame
		sizes.append(game.ship.sailors.size())
		masses.append(game.ship.total_mass() - game.ship.cargo_mass())
	_check("choosing 1, 2, 3, 4 puts %s sailors in the boat; hull and crew then weigh %s kg" % [str(sizes), str(masses)],
		sizes == [1, 2, 3, 4] and is_equal_approx(masses[0], Tuning.HULL_MASS + Tuning.SAILOR_MASS)
		and is_equal_approx(masses[3], Tuning.HULL_MASS + 4 * Tuning.SAILOR_MASS))
	game.choose_crew(4, 2)
	print("  start screen says:\n    " + game.hud.crew_text().replace("\n", "\n    "))
	_check("4 disciples with 2 bots: Red and Green are players, Yellow and Purple the computer",
		game._is_player(0) and game._is_player(1) and not game._is_player(2) and not game._is_player(3)
		and game.hud.crew_text().contains("Red, Green") and game.hud.crew_text().contains("Yellow, Purple"))
	var cards := []
	for seat in 4:
		cards.append(game.hud.seat_card_text(seat))
	_check("the seat cards on the start screen say %s" % ", ".join(cards),
		cards == ["Red: Player", "Green: Player", "Yellow: Computer", "Purple: Computer"])
	game.choose_crew(2, 1)
	_check("with 2 disciples, 1 of them the computer, the cards say %s and %s; the other two seats are empty" % [
		game.hud.seat_card_text(0), game.hud.seat_card_text(1)],
		game.hud.seat_card_text(0) == "Red: Player" and game.hud.seat_card_text(1) == "Green: Computer"
		and game.hud.seat_card_text(2) == "Yellow: " + Tuning.TEXT_ROLE_EMPTY
		and game.hud.seat_card_text(3) == "Purple: " + Tuning.TEXT_ROLE_EMPTY)
	_check("on the start screen a word in [brackets] is drawn as a key cap: \"Hold [Space]\" gives %s" % str(Hud.key_pieces("Hold [Space]")),
		Hud.key_pieces("Hold [Space]") == [["Hold", false], ["Space", true]]
		and Hud.key_pieces("[B] change") == [["B", true], ["change", false]])
	game.choose_crew(3, 7)
	_check("there is always at least one player: asking for 7 bots among 3 disciples gives %d" % game.bot_count,
		game.bot_count == 2 and game.player_count() == 1)
	game.choose_crew(9, 0)
	_check("never more than 4 disciples (asked for 9, got %d)" % game.crew_size, game.crew_size == 4)
	game.choose_crew(4, 2)
	game.start_game()
	game.ship.sail_out = 0.0
	var leak = game.spawn_leak()
	await physics_frame   # the solid mast first nudges the sailor who starts next to it
	var starts := []
	for sailor in game.ship.sailors:
		starts.append(sailor.deck_position)
	var patch_wait := 0.0
	while game.ship.leaks.has(leak) and patch_wait < 30.0:
		await physics_frame
		patch_wait += dt
	_check("2 players and 2 bots, a leak appears: the players' sailors stand still, a bot patches it after %.1f s" % patch_wait,
		not game.ship.leaks.has(leak) and game.ship.sailors[0].deck_position == starts[0]
		and game.ship.sailors[1].deck_position == starts[1]
		and game.stats[2]["patched"] + game.stats[3]["patched"] == 1)
	game.choose_crew(1, 0)
	_check("once the storm has begun the crew can no longer be changed (still %d)" % game.crew_size, game.crew_size == 4)
	game.free()
	game = _new_start_screen()
	await physics_frame
	_check("\"play again\" keeps the choice: %d disciples, %d bots" % [game.crew_size, game.bot_count],
		game.crew_size == 4 and game.bot_count == 2)
	game.choose_crew(2, 0)
	game.start_game()
	game.ship.sail_out = 0.0
	leak = game.spawn_leak()
	await _run_seconds(6.0)
	var seen := []
	for i in 3:
		seen.append(game.keyboard_sailor + 1)
		game.switch_keyboard_sailor()
	_check("2 players, no bots: nobody patches the leak by themselves, and the switch key goes %s" % str(seen),
		game.ship.leaks.has(leak) and seen == [1, 2, 1])
	game.free()
	Main_script.remembered_crew = 0

	var alone = Main.instantiate()
	alone.sound_enabled = false
	alone.skip_intro = true
	alone.random_seed = 7
	alone.crew_size = 1
	alone.bot_count = 0
	root.add_child(alone)
	alone.ship.sail_out = 0.0
	# The ship rides up and down on the waves and a first leak lets water in, so
	# compare the averages of weight and pushed-aside water over the same while.
	var pushed_aside := 0.0
	var weighed := 0.0
	var steps := int(12.0 / dt)
	for step in steps:
		await physics_frame
		pushed_aside += alone.ship.displaced_water_mass / steps
		weighed += alone.ship.total_mass() / steps
	var full = _new_game()
	_check("alone in the boat: 1 sailor; over 12 s the ship weighs %.0f kg on average and pushes aside %.0f kg of water (Archimedes)" % [
		weighed, pushed_aside], alone.ship.sailors.size() == 1
		and absf(pushed_aside - weighed) < CREW_FLOAT_TOLERANCE * weighed)
	_check("the lighter boat can take more water before it sinks: %.0f litres alone, %.0f with four" % [
		alone.ship.sink_volume() * 1000.0, full.ship.sink_volume() * 1000.0],
		is_equal_approx(alone.ship.sink_volume() - full.ship.sink_volume(), 3 * Tuning.SAILOR_MASS / Tuning.WATER_DENSITY))
	_check("the score at the end has one line: '%s'" % alone.score_text(), alone.score_text().count("\n") == 0)
	alone.free()
	full.free()
	_check("a smaller crew gets fewer leaks: at storm level 4 a new leak every %.0f s for four, %.0f s for two, %.0f s for one" % [
		Storm.leak_interval(4, 4), Storm.leak_interval(4, 2), Storm.leak_interval(4, 1)],
		is_equal_approx(Storm.leak_interval(4, 4), Storm.leak_interval(4)) and is_equal_approx(Storm.leak_interval(4, 2), 2.0 * Storm.leak_interval(4))
		and is_equal_approx(Storm.leak_interval(4, 1), 4.0 * Storm.leak_interval(4)))


func _fish_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 36: a great fish comes when the ship goes down, and only then")
	var game = _new_game()
	await _run_seconds(1.0)
	_check("no great fish while the ship is afloat", game.great_fish == null)
	game.wake_jesus()
	await _run_seconds(Tuning.CALM_SECONDS + 1.0)
	_check("no great fish in the calm ending", game.great_fish == null and game.ended_by == "calm")
	game.free()
	game = _new_game()
	await physics_frame
	game.ship.add_water(game.ship.sink_volume() * 1.05)
	var waited := 0.0
	while game.great_fish == null and waited < 60.0:
		await physics_frame
		waited += dt
	_check("the fish appears at the moment the ship counts as sunk", game.great_fish != null and game.ended_by == "sunk")
	var fish = game.great_fish
	var start_height: float = fish.height()
	var bow: Vector3 = game.ship.global_transform * Vector3(0.0, 0.0, -Tuning.HULL_LENGTH * 0.5)
	var stern: Vector3 = game.ship.global_transform * Vector3(0.0, 0.0, Tuning.HULL_LENGTH * 0.5)
	var starts_ahead: bool = fish.global_position.distance_to(bow) < fish.global_position.distance_to(stern)
	_check("it starts %.1f m under the water, ahead of the bow, mouth shut" % -start_height,
		start_height < -5.0 and starts_ahead and fish.mouth_open() == 0.0)
	await _run_seconds(Tuning.GREAT_FISH_RISE_SECONDS)
	_check("after %.1f s it is at the surface (%.1f m above the water) with its mouth wide open, and the ship is still in sight" % [
		Tuning.GREAT_FISH_RISE_SECONDS, fish.height()], fish.height() > 0.0 and fish.mouth_open() > 0.95 and game.ship.visible)
	await _run_seconds(Tuning.GREAT_FISH_GULP_SECONDS + 0.1)
	var apart: float = Vector2(fish.global_position.x - game.ship.global_position.x,
		fish.global_position.z - game.ship.global_position.z).length()
	_check("after another %.1f s its mouth has closed around the ship (%.1f m from the middle of the ship) and the ship is gone from sight" % [
		Tuning.GREAT_FISH_GULP_SECONDS, apart], fish.has_swallowed() and fish.mouth_open() < 0.05
		and apart < Tuning.HULL_LENGTH * 0.5 and not game.ship.visible)
	await _run_seconds(Tuning.GREAT_FISH_DIVE_SECONDS + 0.5)
	_check("then it dives: %.1f m under the water when the ending text appears" % -fish.height(),
		fish.height() < -5.0 and game.state == game.State.ENDED)
	_check("the fish fits inside the time the sinking is shown (%.1f of %.1f s)" % [
		Tuning.GREAT_FISH_RISE_SECONDS + Tuning.GREAT_FISH_GULP_SECONDS + Tuning.GREAT_FISH_DIVE_SECONDS, Tuning.SINK_END_SECONDS],
		Tuning.GREAT_FISH_RISE_SECONDS + Tuning.GREAT_FISH_GULP_SECONDS + Tuning.GREAT_FISH_DIVE_SECONDS <= Tuning.SINK_END_SECONDS)
	game.free()


func _look_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 37: the sailor at the steering oar holds its handle in both hands")
	var game = _new_game(true)
	game.ship.rotation.y = deg_to_rad(40.0)
	var helmsman = null
	var waited := 0.0
	while helmsman == null and waited < 30.0:
		await physics_frame
		waited += dt
		for sailor in game.ship.sailors:
			if sailor.helm != null:
				helmsman = sailor
	_check("a bot takes the steering oar", helmsman != null)
	await _run_seconds(0.8)
	helmsman = null
	for sailor in game.ship.sailors:
		if sailor.helm != null:
			helmsman = sailor
	_check("0.8 s later a sailor is still at the oar (the bow is %.0f degrees off the waves)" % absf(rad_to_deg(game.ship.heading_error())),
		helmsman != null)
	if helmsman != null:
		var handle: Vector3 = helmsman.helm.global_position
		var reach := []    # how far each shoulder is from that hand's spot on the handle
		var aim := []      # how many degrees each arm points away from it
		var across: Vector3 = helmsman.get_child(0).global_basis.x.normalized()
		for side in [-1.0, 1.0]:
			var shoulder: Node3D = helmsman.get_child(0).get_node("LeftShoulder" if side < 0.0 else "RightShoulder")
			var spot: Vector3 = handle + across * side * Tuning.HELM_HAND_APART * 0.5
			var arm: Vector3 = shoulder.global_basis * Vector3.DOWN
			reach.append(shoulder.global_position.distance_to(spot))
			aim.append(rad_to_deg(arm.angle_to(spot - shoulder.global_position)))
		var toward: Vector3 = game.ship.to_local(handle) - helmsman.position
		var facing: Vector3 = game.ship.global_basis.inverse() * (helmsman.get_child(0).global_basis * Vector3.FORWARD)
		var facing_off := rad_to_deg(Vector2(facing.x, facing.z).angle_to(Vector2(toward.x, toward.z)))
		print("  the helmsman stands %.2f m from the steering spot, faces %.0f degrees off the handle; his shoulders are %.2f and %.2f m from where his hands go (arms %.2f m long), arms aimed %.1f and %.1f degrees off" % [
			helmsman.deck_position.distance_to(Tuning.WHEEL_SPOT), facing_off, reach[0], reach[1], Models.ARM_LENGTH, aim[0], aim[1]])
		_check("the helmsman has stepped up to the steering spot", helmsman.deck_position.distance_to(Tuning.WHEEL_SPOT) < 0.05)
		_check("he faces the oar's handle", absf(facing_off) < 15.0)
		_check("both arms point at the handle and are long enough to reach it",
			aim[0] < 3.0 and aim[1] < 3.0 and reach[0] <= Models.ARM_LENGTH and reach[1] <= Models.ARM_LENGTH)
		_check("the handle lights up while it is held", game._wheel_glow.visible)
	game.free()
	game = _new_game()
	await _run_seconds(0.5)
	var hanging := true
	for sailor in game.ship.sailors:
		for side in [-1.0, 1.0]:
			var shoulder: Node3D = sailor.get_child(0).get_node("LeftShoulder" if side < 0.0 else "RightShoulder")
			hanging = hanging and shoulder.rotation.is_equal_approx(Models.arm_rest_rotation(side))
	_check("nobody steering: every arm hangs at the side and the handle is dark", hanging and not game._wheel_glow.visible)
	game.free()

	print("\nTEST 38: the water in the ship is drawn where the physics puts it, ending at the floor")
	var yard: RigidBody3D = Ship.new()
	root.add_child(yard)
	var view = null
	for child in yard.get_children():
		if child.get_script() == InsideWaterView:
			view = child
	await _run_seconds(0.5)
	_check("a dry ship shows no water", view != null and view.mesh.get_surface_count() == 0)
	yard.add_water(0.4)
	await _run_seconds(3.0)
	var upright := _drawn_water(yard, view)
	print("  upright, 400 litres: water from %.2f to %.2f m across, at most %.1f mm off the physics surface, deepest edge point %.1f mm" % [
		upright.from, upright.to, upright.off * 1000.0, upright.edge_depth * 1000.0])
	var ripple_most: float = Tuning.INNER_WATER_RIPPLE_STORM * Tuning.INNER_WATER_RIPPLES.size()
	_check("the drawn surface lies on the physics surface (ripples aside) and never under the floor",
		upright.off <= ripple_most + 0.001 and upright.under < 0.001)
	_check("it ends where it meets the floor on both sides, not at a straight edge in the air",
		upright.edge_depth < 0.002 and upright.from < 0.0 and upright.to > 0.0 and absf(upright.from + upright.to) < 0.05)
	for sailor in yard.sailors:
		sailor.place(Vector2(_side, sailor.deck_position.y))
	await _run_seconds(20.0)
	var heeled := _drawn_water(yard, view)
	print("  all sailors to starboard (heel %.1f degrees): water from %.2f to %.2f m across" % [yard.heel_degrees(), heeled.from, heeled.to])
	_check("with the ship heeled to starboard the water has run to the starboard side",
		yard.heel_degrees() > 1.0 and heeled.from + heeled.to > upright.from + upright.to + 0.1 and heeled.edge_depth < 0.002)
	_check("deep water is darker and more solid than shallow water, with a pale rim at the edge",
		InsideWaterView.water_color(0.3).v < InsideWaterView.water_color(0.05).v
		and InsideWaterView.water_color(0.3).a > InsideWaterView.water_color(0.05).a
		and InsideWaterView.water_color(0.0).v > InsideWaterView.water_color(0.05).v)
	yard.free()


## The water surface as drawn on screen, measured against the physics: how
## far across it reaches, how far it is off the level surface, how far any
## point dips under the floor, and how deep the water is at the row ends.
func _drawn_water(ship: RigidBody3D, view) -> Dictionary:
	var result := {"from": INF, "to": -INF, "off": 0.0, "under": 0.0, "edge_depth": 0.0}
	if view.mesh.get_surface_count() == 0:
		return result
	var points: PackedVector3Array = view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var plane: Plane = ship.inside_water_plane()
	for k in points.size():
		var p := points[k]
		var level := (plane.d - plane.normal.x * p.x - plane.normal.z * p.z) / plane.normal.y
		var floor_y := HullShape.inner_bottom_y(p.x)
		result.off = maxf(result.off, absf(p.y - level))
		result.under = maxf(result.under, floor_y - p.y)
		result.from = minf(result.from, p.x)
		result.to = maxf(result.to, p.x)
		var across: int = view._across
		if (k % across == 0 or k % across == across - 1) and absf(p.x) < HullShape.inner_half_beam() - 0.001:
			result.edge_depth = maxf(result.edge_depth, level - floor_y)
	return result


## Builds a fresh ship, puts sailor i at sideways spot spots[i], and runs the
## real physics until the ship lies still. Returns the numbers at rest.
func _settle(spots: Array, water_m3 := 0.0, water_can_flow := true) -> Dictionary:
	var ship: RigidBody3D = Ship.new()
	ship.water_can_flow = water_can_flow
	ship.add_water(water_m3)
	root.add_child(ship)
	for i in ship.sailors.size():
		ship.sailors[i].place(Vector2(spots[i], _rows[i]))
	# Wait until the ship has moved slower than the limit for five seconds on end.
	var speed := INF
	var settled_after := 0.0
	var quiet := 0.0
	while settled_after < SETTLE_SECONDS and quiet < 5.0:
		await physics_frame
		settled_after += 1.0 / Engine.physics_ticks_per_second
		speed = maxf(ship.linear_velocity.length(), ship.angular_velocity.length())
		quiet = quiet + 1.0 / Engine.physics_ticks_per_second if speed < STILL_SPEED * 0.8 else 0.0
	var result := {
		"heel": ship.heel_degrees(), "pitch": ship.pitch_degrees(), "draft": ship.draft(), "freeboard": ship.freeboard(),
		"displaced": ship.displaced_water_mass, "total": ship.total_mass(),
		"water": ship.water_volume, "water_side": ship.water_center_local.x,
		"surface_tilt": _surface_height_spread(ship),
	}
	ship.free()
	_check("ship lies still after %.0f s (remaining speed %.7f)" % [settled_after, speed], speed < STILL_SPEED)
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


## The export settings (export_presets.cfg) say how Godot packs the game into
## stand-alone programs for Linux and Windows. These checks read that file the
## way Godot's packer does. (export.sh also checks a finished build from the
## inside; that needs Godot's export templates, so it is not part of these tests.)
func _export_tests() -> void:
	print("\nTEST 39: the stand-alone Linux and Windows programs pack every sound and leave out the tests and tools")
	var presets := ConfigFile.new()
	_check("the export settings file exists and reads", presets.load("res://export_presets.cfg") == OK)
	var sounds: Array = []
	for file_name in DirAccess.get_files_at("res://audio"):
		if file_name.get_extension() in ["wav", "ogg"]:
			sounds.append("audio/" + file_name)
	for wanted in [["Linux", "Linux"], ["Windows", "Windows Desktop"]]:
		var section := ""
		for candidate in presets.get_sections():
			if presets.get_value(candidate, "name", "") == wanted[0]:
				section = candidate
		_check("there is a %s export" % wanted[0], section != "")
		if section == "":
			continue
		_check("%s: it is made for %s" % [wanted[0], wanted[1]], presets.get_value(section, "platform", "") == wanted[1])
		var include := _filter_list(presets.get_value(section, "include_filter", ""))
		var exclude := _filter_list(presets.get_value(section, "exclude_filter", ""))
		var left_out: Array = []
		for sound in sounds:
			if not _matches_any(sound, include) or _matches_any(sound, exclude):
				left_out.append(sound)
		_check("%s: all %d sound files are packed (left out: %s)" % [wanted[0], sounds.size(), left_out],
			not sounds.is_empty() and left_out.is_empty())
		_check("%s: the game scripts and scenes are not left out" % wanted[0],
			not _matches_any("scripts/main.gd", exclude) and not _matches_any("scenes/main.tscn", exclude))
		_check("%s: the tests and the tools are left out" % wanted[0],
			_matches_any("tests/run_tests.gd", exclude) and _matches_any("tools/make_audio.py", exclude))
		var options := section + ".options"
		_check("%s: the whole game is inside the one program file" % wanted[0],
			presets.get_value(options, "binary_format/embed_pck", false) == true)
		_check("%s: it is built for ordinary 64-bit PCs (and the Steam Deck)" % wanted[0],
			presets.get_value(options, "binary_format/architecture", "") == "x86_64")


func _filter_list(text: String) -> Array:
	var result: Array = []
	for part in text.split(",", false):
		if part.strip_edges() != "":
			result.append(part.strip_edges())
	return result


func _matches_any(path: String, filters: Array) -> bool:
	for filter in filters:
		if path.matchn(filter) or ("res://" + path).matchn(filter):
			return true
	return false


## What a player's controller does, for scripted_controls.
func _pad(move := Vector2.ZERO, action := false) -> Dictionary:
	return {"move": move, "action": action, "wake": false, "steer": 0.0}


## Puts every sailor but the first out of the way, at the bow.
func _clear_deck(game) -> void:
	for i in range(1, game.ship.sailors.size()):
		game.ship.sailors[i].place(Vector2(-0.6 + 0.4 * i, -2.8))


func _handling_tests() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	print("\nTEST 40: holding Esc (or Back on a controller) for %.1f s closes the game" % Tuning.QUIT_HOLD_SECONDS)
	var game = _new_game()
	game.allow_quit = false
	await physics_frame
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _run_seconds(Tuning.QUIT_HOLD_SECONDS * 0.5)
	_check("after holding Esc for %.2f s the game is still open, and says '%s'" % [
		Tuning.QUIT_HOLD_SECONDS * 0.5, game.hud._banner.text], not game.quit_asked
		and game.hud._banner.text.begins_with(Tuning.TEXT_QUITTING.split("%")[0]))
	esc = esc.duplicate()
	esc.pressed = false
	Input.parse_input_event(esc)
	await _run_seconds(0.2)
	esc = esc.duplicate()
	esc.pressed = true
	Input.parse_input_event(esc)
	await _run_seconds(Tuning.QUIT_HOLD_SECONDS * 0.6)
	_check("letting go starts over: another short hold does not close it", not game.quit_asked)
	await _run_seconds(Tuning.QUIT_HOLD_SECONDS * 0.6)
	_check("holding on to %.1f s in all closes the game" % (Tuning.QUIT_HOLD_SECONDS * 1.2), game.quit_asked)
	esc = esc.duplicate()
	esc.pressed = false
	Input.parse_input_event(esc)
	game.free()
	var help_rows := ""
	for row in Tuning.TEXT_START_CONTROLS:
		help_rows += " | ".join(row) + "\n"
	_check("the start screen tells how to close the game", help_rows.contains("[Esc]") and help_rows.contains("[Back]"))
	_check("the ending screen tells it too", Tuning.TEXT_PLAY_AGAIN.contains("Esc"))

	print("\nTEST 41: a player can catch a rolling jar and carry it home instead of being bowled over")
	var caught := Laws.shared_velocity(Tuning.SAILOR_MASS, Vector2.ZERO, Tuning.BARREL_MASS, Vector2(2.0, 0.0))
	var by_hand := Tuning.BARREL_MASS * 2.0 / (Tuning.SAILOR_MASS + Tuning.BARREL_MASS)
	_check("momentum is conserved: a standing %.0f kg sailor catching a %.0f kg jar at 2 m/s moves on with it at %.3f m/s (by hand %.3f)" % [
		Tuning.SAILOR_MASS, Tuning.BARREL_MASS, caught.x, by_hand], absf(caught.x - by_hand) < 1e-6)
	var lean := 16.0
	var along := Vector2(Tuning.GRAVITY * sin(deg_to_rad(lean)), 0.0)
	var pressing := Tuning.GRAVITY * cos(deg_to_rad(lean))
	var alone: float = Laws.sliding_acceleration(along, pressing, Tuning.DECK_GRIP, Vector2.ZERO).x
	var shared_grip: float = Laws.shared_grip(Tuning.DECK_GRIP, Tuning.SAILOR_MASS, Tuning.BARREL_MASS)
	var with_jar: float = Laws.sliding_acceleration(along, pressing, shared_grip, Vector2.ZERO).x
	var with_jar_by_hand := Tuning.GRAVITY * sin(deg_to_rad(lean)) - Tuning.DECK_GRIP * Tuning.SAILOR_MASS \
		* Tuning.GRAVITY * cos(deg_to_rad(lean)) / (Tuning.SAILOR_MASS + Tuning.BARREL_MASS)
	_check("on a deck leaning %.0f degrees a sailor alone stands firm, but holding a jar slips (%.3f m/s2, by hand %.3f): only the sailor's feet grip" % [
		lean, with_jar, with_jar_by_hand], alone == 0.0 and with_jar > 0.0 and absf(with_jar - with_jar_by_hand) < 1e-6)

	game = _new_game()
	await physics_frame
	_clear_deck(game)
	var catcher = game.ship.sailors[0]
	var jar = game.barrel
	_check("a jar that is tied down shows no yellow ring", not jar._home_ring.visible)
	catcher.place(jar.home + Vector2(0.0, 1.2))
	jar.break_loose(Vector2.UP)
	jar.velocity = Vector2(0.0, 2.0)   # rolling straight at the sailor (towards the stern)
	jar._place(jar.home + Vector2(0.0, 0.7))
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	await physics_frame
	await physics_frame
	_check("holding the button, the sailor catches the jar rolling at 2 m/s instead of being knocked over (knocked %.1f s)" % catcher.knocked_left,
		jar.holder == catcher and catcher.knocked_left == 0.0)
	_check("right after the catch they move on together at %.2f m/s (momentum shared, then the feet brake)" % jar.velocity.length(),
		jar.velocity.length() < by_hand + 0.01 and jar.velocity.length() > 0.0)
	_check("above the sailor's head: '%s'" % catcher.activity_text(), catcher.activity_text() == Tuning.TEXT_CARRYING)
	await _run_seconds(0.5)
	_check("held, the jar stays at the sailor's side (%.2f m apart)" % jar.deck_position.distance_to(catcher.deck_position),
		absf(jar.deck_position.distance_to(catcher.deck_position) - (Tuning.BARREL_RADIUS + Tuning.SAILOR_BODY_RADIUS)) < 0.05)
	await process_frame
	var ring_spot: Vector3 = jar.position + jar._home_ring.position
	_check("while it is loose a yellow ring on the floor shows where it belongs (%.2f m from its home spot)" % [
		Vector2(ring_spot.x, ring_spot.z).distance_to(jar.home)], jar._home_ring.visible
		and Vector2(ring_spot.x, ring_spot.z).distance_to(jar.home) < 0.01)
	var walked := 0.0
	while jar.loose and walked < 10.0:
		var to_home: Vector2 = jar.home - jar.deck_position
		game.scripted_controls[0] = _pad(to_home.normalized(), true)
		await physics_frame
		walked += dt
	_check("walking it to the ring wedges it in place after %.1f s (rope still slack: %.0f%%)" % [walked, jar.rope * 100.0],
		not jar.loose and jar.holder == null and jar.deck_position == jar.home)
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	var tying := 0.0
	while jar.rope < 1.0 and tying < 5.0:
		await physics_frame
		tying += dt
	_check("keeping the button down ties that jar tight in %.1f s (the slackest jar in reach goes first)" % tying,
		jar.rope >= 1.0 and not jar.loose)
	game.scripted_controls[0] = _pad(Vector2.ZERO, false)
	await _run_seconds(0.1)
	_check("tied down, the yellow ring is gone", not jar._home_ring.visible)

	catcher.place(Vector2(0.0, 0.6))   # mid-ship, well away from the jars' home spots
	jar.break_loose(Vector2.UP)
	jar.velocity = Vector2.ZERO
	jar._place(catcher.deck_position + Vector2(0.0, -0.55))
	game.scripted_controls[0] = _pad(Vector2.ZERO, false)
	await physics_frame
	await physics_frame
	_check("next to a loose jar a player is told: '%s'" % catcher.activity_text(), catcher.activity_text() == Tuning.TEXT_HINT_GRAB)
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	await physics_frame
	game.scripted_controls[0] = _pad(Vector2(1.0, 0.0), true)
	await _run_seconds(0.3)
	game.scripted_controls[0] = _pad(Vector2.ZERO, false)
	await physics_frame
	var rolling_on: float = jar.velocity.length()
	await physics_frame
	_check("letting go while walking: the jar rolls on by itself at %.2f m/s" % rolling_on,
		jar.holder == null and jar.loose and rolling_on > 1.0)
	game.free()

	game = _new_game(true)
	await physics_frame
	game.loosen_barrel()
	var bot_held := false
	for step in int(20.0 / dt):
		await physics_frame
		for one in game.barrels:
			if one.holder != null:
				bot_held = true
	_check("bots still push jars home as before and never catch them (20 s with a loose jar)", not bot_held)
	game.free()

	print("\nTEST 42: the steering oar can be grabbed in a storm")
	game = _new_game()
	await physics_frame
	var too_near := 0
	for i in 300:
		var leak = game.spawn_leak()
		if leak.deck_position.distance_to(Tuning.WHEEL_SPOT) <= Tuning.LEAK_PATCH_REACH:
			too_near += 1
		game.ship.leaks.erase(leak)
		leak.free()
	_check("300 random leaks: none opens within patching reach (%.1f m) of the oar (%d did)" % [
		Tuning.LEAK_PATCH_REACH, too_near], too_near == 0)
	_clear_deck(game)
	var helmsman = game.ship.sailors[0]
	var side_leak = game.ship.add_leak(Tuning.WHEEL_SPOT + Vector2(-0.4, -0.75))
	helmsman.place(Tuning.WHEEL_SPOT + Vector2(-0.15, -0.2))   # oar 0.25 m away, leak 0.6 m
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	await physics_frame
	_check("with a leak in reach too, the button takes the oar when the oar is closer (steering: %s)" % (helmsman.helm != null),
		helmsman.helm != null and side_leak.patch_seconds == 0.0)
	game.ship.leaks.erase(side_leak)
	side_leak.free()
	game.scripted_controls[0] = _pad(Vector2.ZERO, false)
	await physics_frame
	var far_spot: Vector2 = Tuning.WHEEL_SPOT + Vector2(-0.85, 0.0)
	helmsman.place(far_spot)
	helmsman.slide_velocity = Vector2.ZERO
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	await physics_frame
	_check("standing firm %.2f m from the oar is too far to grab it (reach %.1f m)" % [0.85, Tuning.WHEEL_REACH],
		helmsman.helm == null)
	game.scripted_controls[0] = _pad(Vector2.ZERO, false)
	await physics_frame
	helmsman.place(far_spot)
	helmsman.slide_velocity = Vector2(-0.5, 0.0)
	game.scripted_controls[0] = _pad(Vector2.ZERO, true)
	await physics_frame
	_check("slipping past at the same distance, the sailor lunges and grabs it (reach %.1f m)" % Tuning.WHEEL_LUNGE_REACH,
		helmsman.helm != null and helmsman.slide_velocity == Vector2.ZERO)
	game.free()


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
