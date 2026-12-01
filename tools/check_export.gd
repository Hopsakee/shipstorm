extends SceneTree
## Checks a finished Linux build from the inside. export.sh lets the Godot
## editor open the built program (build/shipstorm.x86_64) as if it were the
## project, without graphics, and this script looks at what was packed in it.
## (The built program itself cannot run scripts like this one: Godot leaves
## that out of finished games.) It checks that:
##   - every sound file from the audio/ folder is there, the same size, and
##     can be played (opened as sound);
##   - the hull model (assets/hull.glb) is there;
##   - the game itself starts, and its sound player finds the soundtrack, the
##     wind and the sailors' voices;
##   - the tests and the tools were left out.
## It prints one line per check and quits with 0 when all passed.
## Run from an empty folder as:
##   godot --headless --main-pack /full/path/build/shipstorm.x86_64 -s /full/path/tools/check_export.gd -- /full/path/audio

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("Give the audio folder of the project after --")
		quit(2)
		return
	var source_dir: String = args[0]
	print("Checking the packed game (Godot %s)" % Engine.get_version_info()["string"])

	var names := DirAccess.get_files_at(source_dir)
	var sounds := 0
	var missing: Array = []
	var broken: Array = []
	for file_name in names:
		var extension := file_name.get_extension()
		if extension != "wav" and extension != "ogg":
			continue
		sounds += 1
		var packed := "res://audio/" + file_name
		if not FileAccess.file_exists(packed):
			missing.append(file_name)
			continue
		var same_size := FileAccess.open(packed, FileAccess.READ).get_length() \
			== FileAccess.open(source_dir.path_join(file_name), FileAccess.READ).get_length()
		var stream = AudioStreamWAV.load_from_file(packed) if extension == "wav" \
			else AudioStreamOggVorbis.load_from_file(packed)
		if stream == null or not same_size:
			broken.append(file_name)
	_check("the audio folder has sound files to pack (%d found)" % sounds, sounds > 0)
	_check("every sound file is packed into the program (missing: %s)" % [missing], missing.is_empty())
	_check("every packed sound file is whole and opens as sound (broken: %s)" % [broken], broken.is_empty())

	_check("the hull model is packed into the program", FileAccess.file_exists("res://assets/hull.glb"))

	var scene: PackedScene = load("res://scenes/main.tscn")
	_check("the game scene is packed and loads", scene != null)
	if scene != null:
		var game := scene.instantiate()
		root.add_child(game)
		for i in 10:
			await process_frame
		var audio := _find_audio(game)
		_check("the game starts and has its sound player", audio != null)
		if audio != null:
			for sound in ["music_calm", "music_storm", "wind", "rain", "waves", "calm_chord", "voice_peace"]:
				_check("the running game finds the sound '%s'" % sound, audio.has_sound(sound))
		game.queue_free()
		await process_frame

	_check("the scripts folder is packed (so the next two checks can see folders)",
		DirAccess.dir_exists_absolute("res://scripts"))
	_check("the tests are left out", not DirAccess.dir_exists_absolute("res://tests"))
	_check("the sound-making tools are left out", not DirAccess.dir_exists_absolute("res://tools"))

	print("\n%s" % ("THE PACKED GAME IS COMPLETE" if _failures == 0 else "%d CHECK(S) FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


## The game's sound player is the node that answers "has_sound".
func _find_audio(node: Node) -> Node:
	if node.has_method("has_sound"):
		return node
	for child in node.get_children():
		var found := _find_audio(child)
		if found != null:
			return found
	return null


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failures += 1
