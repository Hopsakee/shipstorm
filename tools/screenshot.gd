extends SceneTree
## Takes one picture of the game, always the same way, so that two versions of
## the looks can be laid side by side. A crew of four bots plays a fixed game
## (the same seed gives the same game); the storm is set to a chosen level,
## and after a chosen number of seconds the screen is saved as a PNG.
## Looks only: nothing here is used by the game itself.
##
## It needs a screen to draw on. Without a monitor, give it a pretend one:
##   SHOT_OUT=/tmp/shot.png xvfb-run -a -s '-screen 0 1280x720x24' \
##     godot --path . --fixed-fps 60 -s tools/screenshot.gd
## Settings (environment variables, all optional except SHOT_OUT):
##   SHOT_OUT     = where to save the picture
##   SHOT_SECONDS = game seconds to play before the picture (default 22)
##   SHOT_LEVEL   = storm level to start at (default 7)
##   SHOT_SEED    = which fixed game to play (default 1)
##   SHOT_HUD     = 0 hides the texts and bars drawn over the game (default 1)
##   SHOT_FOV     = the camera's opening angle in degrees; smaller looks closer (default: the game's own)

const Main = preload("res://scenes/main.tscn")
const Tuning = preload("res://scripts/tuning.gd")


func _initialize() -> void:
	_shoot.call_deferred()


func _setting(name: String, fallback: float) -> float:
	var text := OS.get_environment(name)
	return float(text) if text != "" else fallback


func _shoot() -> void:
	var game = Main.instantiate()
	game.all_bots = true
	game.skip_intro = true
	game.sound_enabled = false
	game.random_seed = int(_setting("SHOT_SEED", 1.0))
	root.add_child(game)
	# Jump the storm's clock ahead to the wanted level.
	game.storm_seconds = (_setting("SHOT_LEVEL", 7.0) - 1.0) * Tuning.STORM_STEP_SECONDS + 1.0
	if _setting("SHOT_HUD", 1.0) == 0.0:
		game.hud.visible = false
	if OS.get_environment("SHOT_FOV") != "":
		game._camera.fov = _setting("SHOT_FOV", Tuning.CAMERA_FOV)
	var seconds := _setting("SHOT_SECONDS", 22.0)
	# Drawing every frame without a graphics card is slow, so only draw at the end.
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true
	var started := Time.get_ticks_msec()
	while game.play_seconds < seconds:
		await physics_frame
	print("SHOT played %.1f s in %d ms" % [game.play_seconds, Time.get_ticks_msec() - started])
	root.disable_3d = false
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	picture.save_png(OS.get_environment("SHOT_OUT"))
	print("SHOT saved %s (%dx%d) at play time %.1f s, storm level %d" % [
		OS.get_environment("SHOT_OUT"), picture.get_width(), picture.get_height(),
		game.play_seconds, game.storm_level])
	quit()
