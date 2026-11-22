extends Node
## Sound. All sound files live in the folder audio/ and are made by
## tools/make_audio.py. This script plays them: a soundtrack in three layers
## that are blended by how dangerous things are (same tune and tempo
## throughout, so nothing speeds up), wind, rain and waves that grow with
## the storm, the noises of things on board, and a voice for each sailor.
## Game feel, not physics.

const Tuning = preload("res://scripts/tuning.gd")

const FOLDER := "res://audio/"
const LOOPS := ["music_calm", "music_storm", "music_storm_high", "wind", "rain", "waves",
	"rolling", "leak"]

## Sounds the game can do without: they are real recordings that may not have
## been fetched yet. (Computed stand-ins sounded like machinery and were dropped.)
const OPTIONAL := ["rolling", "sinking"]

var _loops := {}       # name -> player of a sound that repeats
var _sounds := {}      # name -> sound that plays once
var _pool: Array = []
var _next := 0
var _voices: Array = []   # one player per sailor, so a sailor never talks over himself
var _levels := {}      # name -> how loud each repeating sound should be, 0..1


func _ready() -> void:
	for loop_name in LOOPS:
		if not FileAccess.file_exists(FOLDER + loop_name + ".ogg"):
			continue   # a recording that could not be fetched: the game goes without
		var stream := AudioStreamOggVorbis.load_from_file(FOLDER + loop_name + ".ogg")
		if stream == null:
			continue
		stream.loop = true
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = -80.0
		add_child(player)
		player.play()
		_loops[loop_name] = player
		_levels[loop_name] = 0.0
	for i in 10:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)
	for i in Tuning.SAILOR_COUNT:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_voices.append(player)


## How loud each layer of the soundtrack is (0..1). `calm` is true on the
## start screen and after the storm has been stilled. `tension` runs from 0
## (nothing wrong) to 1 (about to sink).
static func music_levels(calm: bool, tension: float) -> Dictionary:
	if calm:
		return {"music_calm": 1.0, "music_storm": 0.0, "music_storm_high": 0.0}
	var high := smoothstep(Tuning.MUSIC_HIGH_FROM, Tuning.MUSIC_HIGH_FULL, tension)
	return {"music_calm": 0.0, "music_storm": 1.0 - 0.3 * high, "music_storm_high": high}


## Called every frame with the state of the game.
## storm: 0 (fair) to 1 (full storm). rolling: speed of the fastest loose jar.
## sail: how much loose sail is flapping, 0..1. leaks: how many are open.
func set_scene(calm: bool, tension: float, storm: float, rolling: float, sail: float, leaks: int) -> void:
	var music := music_levels(calm, tension)
	for layer in music:
		_levels[layer] = music[layer] * Tuning.MUSIC_VOLUME
	_levels["wind"] = 0.0 if calm else lerpf(0.15, 1.0, storm)
	_levels["waves"] = lerpf(0.35, 1.0, 0.0 if calm else storm)
	_levels["rain"] = 0.0 if calm else smoothstep(0.15, 0.5, storm)
	_levels["rolling"] = clampf(rolling / 2.0, 0.0, 1.0)
	_levels["leak"] = clampf(leaks / 4.0, 0.0, 1.0) * 0.6


func _process(delta: float) -> void:
	# Every repeating sound glides to its wanted loudness, so nothing jumps.
	for loop_name in _loops:
		var player: AudioStreamPlayer = _loops[loop_name]
		var now := db_to_linear(player.volume_db)
		var wanted: float = _levels.get(loop_name, 0.0)
		player.volume_db = linear_to_db(maxf(move_toward(now, wanted, delta * 0.6), 0.0001))


## Plays a sound once. `pitch` above 1 makes it higher and shorter.
func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	var stream = _load(sound)
	if stream == null:
		return
	var player: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(maxf(volume, 0.0001))
	player.play()


## The file name of a spoken line: its letters in lower case, words joined by _.
## "We're sinking!" becomes "we_re_sinking".
static func line_name(text: String) -> String:
	var plain := ""
	for letter in text.to_lower():
		plain += letter if letter >= "a" and letter <= "z" else " "
	return "_".join(plain.split(" ", false))


## A sailor shouts a line in his own voice. `text` is what he shouts, as it
## appears above his head, for example "Bail!".
func voice(sailor: int, text: String) -> void:
	var stream = _load("voice%d_%s" % [sailor % Tuning.SAILOR_COUNT + 1, line_name(text)])
	if stream == null:
		return
	var player: AudioStreamPlayer = _voices[sailor % _voices.size()]
	player.stream = stream
	player.volume_db = linear_to_db(Tuning.VOICE_VOLUME)
	player.play()


## Has the game got this sound? (Used by the tests.)
func has_sound(sound: String) -> bool:
	return _loops.has(sound) or _load(sound) != null


func _load(sound: String):
	if not _sounds.has(sound):
		var path := FOLDER + sound + ".wav"
		_sounds[sound] = AudioStreamWAV.load_from_file(path) if FileAccess.file_exists(path) else null
	return _sounds[sound]
