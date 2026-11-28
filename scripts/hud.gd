extends CanvasLayer
## Everything drawn on top of the game: the water bar (the main danger
## gauge), storm level and time, the wave dial, the Jesus meter, the red
## flash when the ship is close to sinking, the start screen and the ending
## with the scores. Looks only: it shows what the game hands to it.

const Tuning = preload("res://scripts/tuning.gd")
const Compass = preload("res://scripts/compass.gd")

const HELP_TEXT := "Walk: stick, or arrows / WASD\n" \
	+ "Take in the sail, patch, steer, tie a jar,\n" \
	+ "pull in a mate: hold A, or Space\n" \
	+ "Bail: hit A or Space, the faster the better\n" \
	+ "Wake Jesus: hold Y, or Enter, next to him\n" \
	+ "Tab: next sailor    H: this help    F1: numbers\n" \
	+ "Test keys: L leak, K big waves, O barrel,\n" \
	+ "B bots on/off, + and - storm speed"

var _bar: ProgressBar
var _bar_fill: StyleBoxFlat
var _bar_text: Label
var _storm_text: Label
var _storm_bar: ProgressBar
var _time_text: Label
var _details: Label
var _help: PanelContainer
var _jesus: Label
var _compass: Control
var _compass_text: Label
var _flash: Panel
var _flash_style: StyleBoxFlat
var _banner: Label
var _banner_left := 0.0
var _start: PanelContainer
var _crew_cards: Array = []   # one [card style, name, role] per seat on the start screen
var _crew_size_text: Label
var _crew_bots_text: Label
var _crew_summary := ""
var _ending: PanelContainer
var _ending_title: Label
var _ending_body: Label
var _ending_scores: Label
var _clock := 0.0


func _ready() -> void:
	# Red flash around the screen edges.
	_flash = Panel.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_style = StyleBoxFlat.new()
	_flash_style.bg_color = Color(0, 0, 0, 0)
	_flash_style.border_color = Color(1, 0, 0, 0)
	_flash_style.set_border_width_all(70)
	_flash_style.border_blend = true
	_flash.add_theme_stylebox_override("panel", _flash_style)
	add_child(_flash)

	# Storm level and time, top left.
	var storm_box := _panel(Control.PRESET_TOP_LEFT, 14)
	_storm_text = _text(storm_box, 24, Tuning.ACCENT_COLOR)
	_storm_bar = _bar_control(storm_box, Vector2(230, 10), Tuning.STORM_BAR_COLOR)[0]
	_time_text = _text(storm_box, 20, Tuning.TEXT_COLOR)
	_details = _text(storm_box, 13, Tuning.TEXT_COLOR)
	_details.visible = false

	# Jesus meter and wave dial, top right.
	var right_box := _panel(Control.PRESET_TOP_RIGHT, 14)
	right_box.get_parent().get_parent().grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_jesus = _text(right_box, 20, Tuning.TEXT_COLOR)
	_jesus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass = Compass.new()
	_compass.custom_minimum_size = Vector2(120, 120)
	_compass.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	right_box.add_child(_compass)
	_compass_text = _text(right_box, 16, Tuning.TEXT_COLOR)
	_compass_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Controls, bottom left.
	var help_box := _panel(Control.PRESET_BOTTOM_LEFT, 14)
	_help = help_box.get_parent().get_parent()
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_text(help_box, 14, Tuning.TEXT_COLOR).text = HELP_TEXT

	# The water bar, bottom middle.
	var bar_box := _panel(Control.PRESET_CENTER_BOTTOM, 18)
	var bar_panel: Control = bar_box.get_parent().get_parent()
	bar_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar_text = _text(bar_box, 17, Tuning.TEXT_COLOR)
	_bar_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var made := _bar_control(bar_box, Tuning.BAR_SIZE, Tuning.BAR_COLOR)
	_bar = made[0]
	_bar_fill = made[1]

	# Banner for "Storm level 3".
	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 44)
	_banner.add_theme_color_override("font_color", Tuning.ACCENT_COLOR)
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 110)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	add_child(_banner)

	_build_start_screen()

	# Ending panel.
	var end_box := _panel(Control.PRESET_CENTER, 0, 28)
	_ending = end_box.get_parent().get_parent()
	_ending.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ending.grow_vertical = Control.GROW_DIRECTION_BOTH
	_ending_title = _centered(_text(end_box, 46, Tuning.ACCENT_COLOR))
	_ending_body = _centered(_text(end_box, 22, Tuning.TEXT_COLOR))
	_ending_scores = _centered(_text(end_box, 17, Tuning.TEXT_COLOR))
	_centered(_text(end_box, 20, Tuning.ACCENT_COLOR)).text = Tuning.TEXT_PLAY_AGAIN
	_ending.visible = false


## The start screen, in blocks from top to bottom: the title, one line about
## the game, four seat cards that show who is in the boat (a player, the
## computer, or nobody), how to change that, the controls, and how to begin.
## Keyboard and controller each have their own column, and every key or
## button is drawn as a little key cap, so "B" on the keyboard and "X" on the
## controller cannot be mixed up.
func _build_start_screen() -> void:
	var box := _panel(Control.PRESET_CENTER_LEFT, 14, 24)
	box.add_theme_constant_override("separation", 10)
	_start = box.get_parent().get_parent()
	_start.grow_vertical = Control.GROW_DIRECTION_BOTH
	_centered(_text(box, 34, Tuning.ACCENT_COLOR)).text = Tuning.TEXT_START_TITLE
	_centered(_text(box, 18, Tuning.TEXT_COLOR)).text = Tuning.TEXT_START_BODY

	_header(box, Tuning.TEXT_START_CREW_HEADER)
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 8)
	box.add_child(cards)
	for i in Tuning.SAILOR_COUNT:
		var card := PanelContainer.new()
		card.custom_minimum_size = Tuning.START_CARD_SIZE
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.set_border_width_all(3)
		card.add_theme_stylebox_override("panel", style)
		var inside := VBoxContainer.new()
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(inside)
		var name_label := _centered(_text(inside, 18, Tuning.TEXT_COLOR))
		name_label.text = Tuning.SAILOR_NAMES[i]
		var role := _centered(_text(inside, 14, Tuning.TEXT_COLOR))
		cards.add_child(card)
		_crew_cards.append([style, name_label, role])

	var crew_table := _table(box)
	_crew_size_text = _table_row(crew_table, "", Tuning.TEXT_CREW_SIZE_KEYS, Tuning.TEXT_CREW_SIZE_BUTTONS)
	_crew_bots_text = _table_row(crew_table, "", Tuning.TEXT_CREW_BOTS_KEYS, Tuning.TEXT_CREW_BOTS_BUTTONS)

	_header(box, Tuning.TEXT_START_CONTROLS_HEADER)
	var controls := _table(box)
	for row in Tuning.TEXT_START_CONTROLS:
		_table_row(controls, row[0], row[1], row[2])

	var begin := _keys_line(box, Tuning.TEXT_START_PROMPT, 24)
	begin.alignment = BoxContainer.ALIGNMENT_CENTER
	_centered(_text(box, 15, Tuning.TEXT_COLOR)).text = Tuning.TEXT_START_TRY
	_start.visible = false


## A small heading in capitals, with a thin line under it.
func _header(box: Control, text: String) -> void:
	var label := _text(box, 15, Tuning.ACCENT_COLOR)
	label.text = text
	box.add_child(HSeparator.new())


## A table with three columns: what, keyboard, controller. Its first row is the column titles.
func _table(box: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_text(grid, 13, Tuning.TEXT_COLOR).text = ""
	for title in [Tuning.TEXT_KEYBOARD, Tuning.TEXT_CONTROLLER]:
		var label := _text(grid, 13, Tuning.ACCENT_COLOR)
		label.text = title
	return grid


## One row of a table. Returns the label of its first column.
func _table_row(grid: GridContainer, what: String, keyboard: String, controller: String) -> Label:
	var label := _text(grid, 16, Tuning.TEXT_COLOR)
	label.text = what
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keys_line(grid, keyboard, 15)
	_keys_line(grid, controller, 15)
	return label


## A line of text in which every word in [brackets] is drawn as a key cap.
func _keys_line(box: Control, text: String, font_size: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	box.add_child(line)
	for piece in key_pieces(text):
		if piece[1]:
			var cap := PanelContainer.new()
			var style := StyleBoxFlat.new()
			style.bg_color = Tuning.KEY_CAP_COLOR
			style.set_corner_radius_all(5)
			style.content_margin_left = 7
			style.content_margin_right = 7
			style.content_margin_top = 1
			style.content_margin_bottom = 2
			style.shadow_color = Color(0, 0, 0, 0.5)
			style.shadow_offset = Vector2(0, 2)
			cap.add_theme_stylebox_override("panel", style)
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(cap)
			var label := _text(cap, font_size, Tuning.KEY_CAP_TEXT_COLOR)
			label.text = piece[0]
		else:
			var label := _text(line, font_size, Tuning.TEXT_COLOR)
			label.text = piece[0]
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return line


## Splits "Hold [Space] to steer" into [["Hold", false], ["Space", true], ["to steer", false]]:
## the parts in brackets are key caps.
static func key_pieces(text: String) -> Array:
	var pieces := []
	var rest := text
	while rest != "":
		var open := rest.find("[")
		var close := rest.find("]", open)
		if open < 0 or close < 0:
			pieces.append([rest.strip_edges(), false])
			break
		if rest.substr(0, open).strip_edges() != "":
			pieces.append([rest.substr(0, open).strip_edges(), false])
		pieces.append([rest.substr(open + 1, close - open - 1), true])
		rest = rest.substr(close + 1)
	return pieces.filter(func(piece: Array) -> bool: return piece[0] != "")


## A dark rounded panel at a corner or edge of the screen. Returns the box to put things in.
func _panel(preset: int, offset: int, padding := 12) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Tuning.PANEL_COLOR
	style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, padding)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	margin.add_child(box)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, offset)
	return box


func _text(box: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)
	return label


func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## A rounded bar. Returns [the bar, the style of its filled part].
func _bar_control(box: Control, bar_size: Vector2, color: Color) -> Array:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = bar_size
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(int(bar_size.y * 0.5))
	var back := StyleBoxFlat.new()
	back.bg_color = Tuning.BAR_BACK_COLOR
	back.set_corner_radius_all(int(bar_size.y * 0.5))
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	box.add_child(bar)
	return [bar, fill]


## Minutes and seconds, like 3:07.
static func time_text(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


static func bar_text(danger: float, litres: float) -> String:
	return "Water in the ship: %.0f litres. %.0f%% of what sinks her" % [litres, danger * 100.0]


## How strong the red flash is at a danger level: nothing below the warning
## point, then growing to full just before sinking.
static func flash_strength(danger: float) -> float:
	return clampf((danger - Tuning.DANGER_FLASH_FROM) / (1.0 - Tuning.DANGER_FLASH_FROM), 0.0, 1.0)


func show_state(danger: float, water_danger: float, litres: float, storm_level: int, seconds: float,
		heading_error: float, wave_direction: Vector2, bow_direction: Vector2,
		jesus_text: String, details: String) -> void:
	_bar.value = water_danger
	_bar_fill.bg_color = Tuning.BAR_COLOR.lerp(Tuning.BAR_DANGER_COLOR, danger)
	_bar_text.text = bar_text(water_danger, litres)
	_storm_text.text = "Storm level %d of %d" % [storm_level, Tuning.STORM_MAX_LEVEL]
	_storm_bar.value = float(storm_level) / Tuning.STORM_MAX_LEVEL
	_time_text.text = "Time %s" % time_text(seconds)
	_details.text = details
	_jesus.text = jesus_text
	_compass.wave_direction = wave_direction
	_compass.bow_direction = bow_direction
	_compass.queue_redraw()
	var off := absf(rad_to_deg(heading_error))
	_compass_text.text = "Bow %.0f degrees off the waves" % off
	_compass_text.add_theme_color_override("font_color",
		Tuning.TEXT_COLOR.lerp(Tuning.BAR_DANGER_COLOR, clampf(off / 60.0, 0.0, 1.0)))
	var strength := flash_strength(danger)
	_flash_style.border_color = Color(1, 0, 0, strength * (0.55 + 0.45 * sin(_clock * (6.0 + 10.0 * strength))))


func show_banner(text: String) -> void:
	_banner.text = text
	_banner.visible = true
	_banner_left = 2.5


func show_start() -> void:
	_start.visible = true


## The crew chosen on the start screen: how many disciples are in the boat
## and how many of them are players (the players have the first seats). Each
## seat card shows its sailor's colour and says Player, Computer or not aboard.
func show_crew(disciples: int, players: int) -> void:
	var people := []
	var computer := []
	for i in _crew_cards.size():
		var style: StyleBoxFlat = _crew_cards[i][0]
		var role: Label = _crew_cards[i][2]
		var color: Color = Tuning.SAILOR_COLORS[i]
		if i >= disciples:
			role.text = Tuning.TEXT_ROLE_EMPTY
			style.bg_color = Color(0, 0, 0, 0)
			style.border_color = Tuning.EMPTY_SEAT_COLOR
			_crew_cards[i][1].modulate = Tuning.EMPTY_SEAT_COLOR
			role.modulate = Tuning.EMPTY_SEAT_COLOR
			continue
		_crew_cards[i][1].modulate = Color.WHITE
		role.modulate = Color.WHITE
		style.border_color = color
		if i < players:
			role.text = Tuning.TEXT_ROLE_PLAYER
			style.bg_color = color.darkened(0.35)
			people.append(Tuning.SAILOR_NAMES[i])
		else:
			role.text = Tuning.TEXT_ROLE_COMPUTER
			style.bg_color = color.darkened(0.75)
			computer.append(Tuning.SAILOR_NAMES[i])
	_crew_size_text.text = Tuning.TEXT_CREW_SIZE % disciples
	_crew_bots_text.text = Tuning.TEXT_CREW_BOTS % (disciples - players)
	_crew_summary = "%s\n%s\n%s\n%s" % [_crew_size_text.text, _crew_bots_text.text,
		Tuning.TEXT_CREW_PLAYERS % (", ".join(people) if people.size() > 0 else Tuning.TEXT_CREW_NOBODY),
		Tuning.TEXT_CREW_BOT_NAMES % (", ".join(computer) if computer.size() > 0 else Tuning.TEXT_CREW_NOBODY)]


## What the start screen says about the crew, as plain text (the seat cards
## and the two counts), for the tests.
func crew_text() -> String:
	return _crew_summary


## What one seat card on the start screen says, e.g. "Red: Player".
func seat_card_text(seat: int) -> String:
	return "%s: %s" % [_crew_cards[seat][1].text, _crew_cards[seat][2].text]


func hide_start() -> void:
	_start.visible = false


func is_start_shown() -> bool:
	return _start.visible


func show_ending(title: String, body: String, scores := "") -> void:
	_ending_title.text = title
	_ending_body.text = body
	_ending_scores.text = "\n" + scores + "\n"
	_ending.visible = true
	_help.visible = false
	_flash_style.border_color = Color(1, 0, 0, 0)


func ending_text() -> String:
	return _ending_title.text + "\n" + _ending_body.text if _ending.visible else ""


func set_details_visible(shown: bool) -> void:
	_details.visible = shown


func set_help_visible(shown: bool) -> void:
	_help.visible = shown


func is_help_visible() -> bool:
	return _help.visible


func _process(delta: float) -> void:
	_clock += delta
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_left <= 0.0:
			_banner.visible = false
