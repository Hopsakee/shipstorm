extends "res://scripts/cargo.gd"
## Jesus, asleep in the stern. Any sailor can walk to him and hold the wake
## button to wake him. The worse things get, the more he tosses in his sleep.

const Tuning = preload("res://scripts/tuning.gd")
const HullShape = preload("res://scripts/hull_shape.gd")

var asleep := true
## How many seconds a sailor has been holding the wake button next to him.
var wake_seconds := 0.0
var deck_position := Vector2.ZERO
var _body: MeshInstance3D
var _zzz: Label3D
var _clock := 0.0
var _restless := 0.0


func setup() -> void:
	mass = Tuning.JESUS_MASS
	center_height = Tuning.SAILOR_RADIUS
	deck_position = Tuning.JESUS_SPOT
	position = Vector3(deck_position.x, HullShape.inner_bottom_y(deck_position.x), deck_position.y)
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Tuning.SAILOR_RADIUS
	capsule.height = Tuning.SAILOR_HEIGHT
	_body.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Tuning.JESUS_COLOR
	_body.material_override = material
	add_child(_body)
	_zzz = Label3D.new()
	_zzz.text = "Zzz"
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.no_depth_test = true
	_zzz.font_size = Tuning.LABEL_FONT_SIZE
	_zzz.outline_size = Tuning.LABEL_OUTLINE_SIZE
	_zzz.position.y = Tuning.SAILOR_RADIUS * 4.0
	add_child(_zzz)
	_pose()


## One time step of waking. `held` says whether a sailor stands next to him
## and holds the wake button. Letting go starts over. Returns true the
## moment he wakes.
func wake_step(held: bool, delta: float) -> bool:
	if not asleep:
		return false
	wake_seconds = wake_seconds + delta if held else 0.0
	if wake_seconds >= Tuning.JESUS_WAKE_SECONDS:
		asleep = false
		_pose()
		return true
	return false


## How restless he is, 0 (sound asleep) to 1 (tossing and turning).
func set_restless(amount: float) -> void:
	_restless = clampf(amount, 0.0, 1.0)


func _process(delta: float) -> void:
	_clock += delta * (1.0 + 4.0 * _restless)
	_pose()


## Looks only: lying down and tossing while asleep, standing up when awake.
func _pose() -> void:
	if asleep:
		_body.position.y = Tuning.SAILOR_RADIUS
		_body.rotation_degrees = Vector3(0.0, 0.0,
			90.0 + sin(_clock * 2.0) * Tuning.JESUS_RESTLESS_DEGREES * _restless)
		_zzz.visible = true
	else:
		_body.position.y = Tuning.SAILOR_HEIGHT * 0.5
		_body.rotation_degrees = Vector3.ZERO
		_zzz.visible = false


## Words for the on-screen Jesus meter.
func mood_text() -> String:
	if not asleep:
		return "Jesus is awake"
	if _restless < 0.25:
		return "(-_-) zZz   Jesus sleeps peacefully"
	if _restless < 0.5:
		return "(-_-;) zz   Jesus stirs in his sleep"
	if _restless < 0.75:
		return "(>_<) z   Jesus sleeps restlessly"
	return "(>_<;)!   Jesus tosses and turns"
