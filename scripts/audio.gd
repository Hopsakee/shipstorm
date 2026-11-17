extends Node
## Sound, made by the program itself (no sound files): a simple tune whose
## tempo speeds up as the danger rises, a blip when a sailor shouts, and a
## gentle chord when the storm is calmed. Game feel, not physics.

const Tuning = preload("res://scripts/tuning.gd")

const SAMPLE_RATE := 22050
## The tune: steps of a minor scale above the base note, one per half beat (-1 = rest).
const TUNE := [0, 3, 7, 3, 5, 3, 0, -1, 0, 3, 7, 10, 7, 5, 3, -1]
const BASE_NOTE_HZ := 220.0

var danger := 0.0
var playing := true
var _players: Array = []
var _next_player := 0
var _note: AudioStreamWAV
var _drum: AudioStreamWAV
var _rumble: AudioStreamWAV
var _clock := 0.0
var _step := 0


func _ready() -> void:
	_note = _make_tone(BASE_NOTE_HZ, 0.35, 6.0)
	_drum = _make_tone(70.0, 0.2, 14.0)
	_rumble = _make_noise(1.6, 2.5)
	for i in 6:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## Seconds between two notes of the tune at a danger level (0 = calm, 1 = sinking).
static func note_seconds(danger_level: float) -> float:
	var bpm := lerpf(Tuning.MUSIC_BPM_CALM, Tuning.MUSIC_BPM_PANIC, clampf(danger_level, 0.0, 1.0))
	return 60.0 / bpm / 2.0


func _process(delta: float) -> void:
	if not playing:
		return
	_clock += delta
	if _clock < note_seconds(danger):
		return
	_clock = 0.0
	var semitones: int = TUNE[_step % TUNE.size()]
	if semitones >= 0:
		_play(_note, pow(2.0, semitones / 12.0), -14.0)
	if _step % 2 == 0:
		_play(_drum, 1.0, -8.0)
	_step += 1


## A short high blip for a shout.
func shout_blip() -> void:
	_play(_note, 3.0, -10.0)


## A low plop for a scoop of water thrown overboard.
## The faster the sailor bails (cubic metres per second), the higher the plop.
func scoop_plop(rate := 0.0) -> void:
	_play(_drum, 2.5 + rate * 40.0, -6.0)


## A bright double note when a leak is patched.
func patched_ding() -> void:
	_play(_note, 2.0, -8.0)
	_play(_note, 2.52, -8.0)


## A roll of thunder after a lightning flash.
func thunder() -> void:
	_play(_rumble, 1.0, -4.0)


## The storm is calmed: the tune stops and a soft chord sounds.
func play_calm() -> void:
	playing = false
	for semitones in [0, 4, 7, 12]:
		_play(_note, pow(2.0, semitones / 12.0) * 0.5, -12.0)


## A low falling note for the sinking ending.
func play_sunk() -> void:
	playing = false
	_play(_note, 0.25, -8.0)


func _play(stream: AudioStreamWAV, pitch: float, volume_db: float) -> void:
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


## Builds a short fading tone as sound data.
func _make_tone(frequency: float, seconds: float, fade: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var value := sin(TAU * frequency * t) * exp(-fade * t)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream


## Builds a fading low rumble out of smoothed random noise, as sound data.
func _make_noise(seconds: float, fade: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var generator := RandomNumberGenerator.new()
	generator.seed = 1
	var smooth := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		smooth = lerpf(smooth, generator.randf_range(-1.0, 1.0), 0.04)
		data.encode_s16(i * 2, int(clampf(smooth * 6.0 * exp(-fade * t), -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
