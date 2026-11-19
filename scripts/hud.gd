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

	# Start screen.
	var start_box := _panel(Control.PRESET_CENTER_LEFT, 14, 22)
	_start = start_box.get_parent().get_parent()
	_start.grow_vertical = Control.GROW_DIRECTION_BOTH
	_centered(_text(start_box, 34, Tuning.ACCENT_COLOR)).text = Tuning.TEXT_START_TITLE
	_centered(_text(start_box, 17, Tuning.TEXT_COLOR)).text = Tuning.TEXT_START_BODY
	_centered(_text(start_box, 15, Tuning.TEXT_COLOR)).text = "\n" + HELP_TEXT.get_slice("\nTab", 0) + "\n"
	_centered(_text(start_box, 24, Tuning.ACCENT_COLOR)).text = Tuning.TEXT_START_PROMPT
	_start.visible = false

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
