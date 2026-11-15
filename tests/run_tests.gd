extends SceneTree
## Headless physics tests. Run with ./run_tests.sh
## Each test builds the real ship, puts the sailors somewhere, lets the real
## physics run until the ship lies still, and then checks the numbers.

const Tuning = preload("res://scripts/tuning.gd")
const Ship = preload("res://scripts/ship.gd")
const Sailor = preload("res://scripts/sailor.gd")
const Main = preload("res://scenes/main.tscn")

const SETTLE_SECONDS := 30.0     # every case runs this long, far more than the ship needs to calm down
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
	print("Hull %.1f x %.1f x %.1f m, %.0f kg. %d sailors of %.0f kg. Total %.0f kg." % [
		Tuning.HULL_LENGTH, Tuning.HULL_BEAM, Tuning.HULL_DEPTH, Tuning.HULL_MASS,
		Tuning.SAILOR_COUNT, Tuning.SAILOR_MASS, Ship.total_mass()])
	print("'On one side' means %.2f m from the centreline.\n" % _side)

	print("TEST 1: at rest, displaced water mass equals mass of ship and crew")
	var center: Dictionary = await _settle([0.0, 0.0, 0.0, 0.0])
	_report(center)
	_check("displaced water mass = total mass (%.3f vs %.3f kg)" % [center.displaced, Ship.total_mass()],
		absf(center.displaced - Ship.total_mass()) < MASS_TOLERANCE_KG)
	_check("draft matches Archimedes for a box (%.4f vs %.4f m)" % [center.draft, Ship.expected_draft()],
		absf(center.draft - Ship.expected_draft()) < 1e-4)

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
		absf(right.displaced - Ship.total_mass()) < MASS_TOLERANCE_KG
		and absf(left.displaced - Ship.total_mass()) < MASS_TOLERANCE_KG)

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
	_check("a sailor cannot leave the deck (stops at %.2f, %.2f m)" % [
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

	print("\n%s" % ("ALL TESTS PASSED" if _failures == 0 else "%d TEST(S) FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## Builds a fresh ship, puts sailor i at sideways spot spots[i], and runs the
## real physics until the ship lies still. Returns the numbers at rest.
func _settle(spots: Array) -> Dictionary:
	var ship: RigidBody3D = Ship.new()
	root.add_child(ship)
	for i in ship.sailors.size():
		ship.sailors[i].place(Vector2(spots[i], _rows[i]))
	for step in int(SETTLE_SECONDS * Engine.physics_ticks_per_second):
		await physics_frame
	var speed: float = maxf(ship.linear_velocity.length(), ship.angular_velocity.length())
	var result := {
		"heel": ship.heel_degrees(), "pitch": ship.pitch_degrees(), "draft": ship.draft(),
		"displaced": ship.displaced_water_mass,
	}
	ship.free()
	_check("ship lies still after %.0f s (remaining speed %.7f)" % [SETTLE_SECONDS, speed], speed < STILL_SPEED)
	return result


func _report(r: Dictionary) -> void:
	print("  heel %+.6f degrees, pitch %+.6f degrees, draft %.4f m, displaced water %.3f kg" % [
		r.heel, r.pitch, r.draft, r.displaced])


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
