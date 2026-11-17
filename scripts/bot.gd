extends RefCounted
## A computer-controlled sailor. Any seat without a player gets one. Each
## step it looks at what is wrong with the ship, picks the most urgent job
## nobody else has taken, walks there and does it. Game rules, not physics.
## Personalities: DILIGENT works at once, LAZY dawdles, WAKER goes to wake
## Jesus as soon as things look a little bad.

const Tuning = preload("res://scripts/tuning.gd")

enum Personality { DILIGENT, LAZY, WAKER }

var personality := Personality.DILIGENT
var job := ""            # what it is doing now: "", "leak", "barrel", "wheel", "bail", "wake"
var _job_key = null      # which leak, when the job is a leak


## What this bot was busy with last step, so the others leave it alone:
## the leak it was patching, or "wheel" or "barrel". Null when it holds nothing.
func held_job():
	if job == "leak":
		return _job_key
	if job == "wheel" or job == "barrel":
		return job
	return null
var _waited := 0.0


## Decides what this sailor does this step. `claims` lists jobs already
## taken by other bots this step; the bot adds its own. Returns:
## move = direction to walk in the ship's own directions (length 0..1),
## action = hold the action button, wake = hold the wake button,
## steer = how far to push the wheel (-1..1).
func decide(index: int, ship, barrel, jesus, claims: Dictionary, delta: float,
		may_steer := true) -> Dictionary:
	var me = ship.sailors[index]
	var here: Vector2 = me.deck_position
	var result := {"move": Vector2.ZERO, "action": false, "wake": false, "steer": 0.0}
	var speed := 1.0 if personality != Personality.LAZY else Tuning.BOT_LAZY_SPEED

	if personality == Personality.WAKER and jesus != null and jesus.asleep \
			and ship.danger() >= Tuning.BOT_WAKER_DANGER:
		job = "wake"
		result["move"] = _towards(here, jesus.deck_position, Tuning.JESUS_REACH * 0.7) * speed
		result["wake"] = here.distance_to(jesus.deck_position) <= Tuning.JESUS_REACH
		return result

	# Score every job that is open; the highest score wins.
	var best_score := 0.0
	var best_job := ""
	var best_key = null
	for leak in ship.leaks:
		if claims.has(leak) and claims[leak] != index:
			continue
		var score: float = 100.0 + ship.leak_flow(leak) * 1000.0 - here.distance_to(leak.deck_position) * 3.0
		if job == "leak" and _job_key == leak:
			score += 30.0
		if score > best_score:
			best_score = score
			best_job = "leak"
			best_key = leak
	var off_course := absf(rad_to_deg(ship.heading_error()))
	var keep_wheel := job == "wheel" and off_course > Tuning.BOT_STEER_UNTIL_DEGREES
	# With a real player in the game the wheel is the players' job: bots keep off it.
	if may_steer and claims.get("wheel", index) == index and (off_course > Tuning.BOT_STEER_FROM_DEGREES or keep_wheel):
		var score := 90.0 + off_course + (30.0 if job == "wheel" else 0.0)
		if score > best_score:
			best_score = score
			best_job = "wheel"
	if barrel != null and barrel.loose and claims.get("barrel", index) == index:
		var score := 80.0 + (30.0 if job == "barrel" else 0.0)
		if score > best_score:
			best_score = score
			best_job = "barrel"
	var deepest: Vector2 = ship.deepest_water_spot()
	var depth: float = ship.water_depth_at(deepest)
	if depth > Tuning.BOT_BAIL_FROM_DEPTH:
		var score := 50.0 + depth * 100.0
		if score > best_score:
			best_score = score
			best_job = "bail"

	# A lazy bot dawdles before it starts on something new.
	if best_job != job or best_key != _job_key:
		_waited = 0.0
	job = best_job
	_job_key = best_key
	if job == "leak":
		claims[best_key] = index
	elif job == "wheel" or job == "barrel":
		claims[job] = index
	_waited += delta
	if personality == Personality.LAZY and _waited < Tuning.BOT_LAZY_REACTION_SECONDS:
		return result

	if job == "leak":
		result["move"] = _towards(here, best_key.deck_position, Tuning.LEAK_PATCH_REACH * 0.6) * speed
		result["action"] = here.distance_to(best_key.deck_position) <= Tuning.LEAK_PATCH_REACH
	elif job == "wheel":
		var at_wheel := here.distance_to(Tuning.WHEEL_SPOT) <= Tuning.WHEEL_REACH
		result["move"] = _towards(here, Tuning.WHEEL_SPOT, Tuning.WHEEL_REACH * 0.5) * speed
		result["action"] = at_wheel
		# Turn the bow back into the waves, easing off as it swings round.
		result["steer"] = clampf(Tuning.BOT_STEER_GAIN * ship.heading_error()
			+ Tuning.BOT_STEER_EASING * ship.angular_velocity.y, -1.0, 1.0)
	elif job == "barrel":
		# Get behind the barrel (on the far side from its home), then walk it home.
		var to_home: Vector2 = Tuning.BARREL_HOME - barrel.deck_position
		var behind: Vector2 = barrel.deck_position - to_home.normalized() \
			* (Tuning.BARREL_RADIUS + Tuning.SAILOR_BODY_RADIUS)
		if here.distance_to(behind) > 0.3 and (here - barrel.deck_position).dot(to_home) > -0.1:
			result["move"] = _towards(here, behind, 0.1) * speed
		else:
			result["move"] = to_home.normalized() * speed
	elif job == "bail":
		var here_depth: float = ship.water_depth_at(here)
		if here_depth >= depth * 0.7 and here_depth > Tuning.BOT_BAIL_FROM_DEPTH:
			result["action"] = true
		else:
			result["move"] = _towards(here, deepest, 0.2) * speed
			result["action"] = here_depth > Tuning.BOT_BAIL_FROM_DEPTH
	return result


## Direction from one spot to another; zero once within `close_enough` metres.
func _towards(from: Vector2, to: Vector2, close_enough: float) -> Vector2:
	var way := to - from
	if way.length() <= close_enough:
		return Vector2.ZERO
	return way.normalized()
