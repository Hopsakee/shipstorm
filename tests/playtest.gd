extends SceneTree
## One whole game played by bots only, without graphics, as fast as the
## computer can. Prints one line with how it went. Run many of these with
## ./run_playtests.sh. Settings come from environment variables:
##   SEED  = a number; the same number gives the same game
##   CREW  = one to four letters separated by commas, one per disciple in
##           the boat: d = diligent, l = lazy,
##           w = wants to wake Jesus early, i = a player who does nothing
##           (with a player aboard the bots leave the steering alone)
##   LIMIT = stop after this many seconds of game time

const Main = preload("res://scenes/main.tscn")
const Bot = preload("res://scripts/bot.gd")


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	var game = Main.instantiate()
	game.all_bots = not OS.get_environment("CREW").contains("i")
	game.skip_intro = true
	game.sound_enabled = false
	game.random_seed = int(OS.get_environment("SEED"))
	var crew := OS.get_environment("CREW").split(",")
	var kinds := {"d": Bot.Personality.DILIGENT, "l": Bot.Personality.LAZY, "w": Bot.Personality.WAKER}
	game.crew_size = crew.size()
	for i in crew.size():
		if crew[i] == "i":
			# A player who does nothing at all. With a player aboard, the bots do not steer.
			game.idle_seats.append(i)
		else:
			game.personalities[i] = kinds[crew[i]]
	root.add_child(game)
	var limit := float(OS.get_environment("LIMIT"))
	var warning_from := -1.0
	while game.state != game.State.ENDED and game.play_seconds < limit:
		await physics_frame
		if game.flash_started_at >= 0.0:
			warning_from = game.flash_started_at
	var water := ""
	for i in game.water_log.size():
		if i % 3 == 0:
			water += "%d " % roundi(game.water_log[i] * 100.0)
	print("RESULT crew=%s seed=%s end=%s time=%s storm_level=%d red_flash_before_end=%s leaks=%d water_percent_every_30s=[%s]" % [
		OS.get_environment("CREW"), OS.get_environment("SEED"),
		game.ended_by if game.ended_by != "" else "still_afloat",
		game.hud.time_text(game.play_seconds), game.storm_level,
		("%.0fs" % (game.play_seconds - warning_from)) if warning_from >= 0.0 else "none",
		game.leaks_spawned, water.strip_edges()])
	quit()
