extends CanvasLayer
## Everything drawn on top of the game: the water bar (the main danger
## gauge), storm level and time, the wave dial, the Jesus meter, the red
## flash when the ship is close to sinking, and the ending texts.
## Looks only: it shows numbers the game hands to it.

const Tuning = preload("res://scripts/tuning.gd")
const Compass = preload("res://scripts/compass.gd")

var _bar: ProgressBar
var _bar_text: Label
var _status: Label
var _details: Label
var _help: Label
var _jesus: Label
var _compass: Control
var _compass_text: Label
var _flash: Panel
var _flash_style: StyleBoxFlat
var _banner: Label
var _banner_left := 0.0
var _ending: PanelContainer
var _ending_title: Label
var _ending_body: Label
var _clock := 0.0


func _ready() -> void:
	# Red flash around the screen edges.
	_flash = Panel.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_style = StyleBoxFlat.new()
	_flash_style.bg_color = Color(0, 0, 0, 0)
	_flash_style.border_color = Color(1, 0, 0, 0)
	_flash_style.set_border_width_all(60)
	_flash_style.border_blend = true
	_flash.add_theme_stylebox_override("panel", _flash_style)
	add_child(_flash)

	_status = _label(Vector2(16, 10), 22)
	_help = _label(Vector2(16, 44), 14)
	_help.text = "Move: stick, or arrows / WASD\n" \
		+ "Action (patch, bail, hold wheel): A, or Space. Tap to bail faster\n" \
		+ "Wake Jesus: hold Y, or Enter, next to him\n" \
		+ "Tab: next sailor     F1: physics numbers\n" \
		+ "Test keys: L leak, K big waves, O barrel loose,\n" \
		+ "B bots on/off, + and - storm speed"
	_details = _label(Vector2(16, 190), 14)

	# Jesus meter and wave dial, top right.
	var right := VBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(right)
	_jesus = Label.new()
	_jesus.add_theme_font_size_override("font_size", 20)
	_jesus.add_theme_color_override("font_color", Color.BLACK)
	_jesus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_jesus)
	_compass = Compass.new()
	_compass.custom_minimum_size = Vector2(110, 110)
	_compass.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.add_child(_compass)
	_compass_text = Label.new()
	_compass_text.add_theme_color_override("font_color", Color.BLACK)
	_compass_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_compass_text)

	# The water bar, bottom middle.
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Tuning.BAR_SIZE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Tuning.BAR_COLOR
	var back := StyleBoxFlat.new()
	back.bg_color = Tuning.BAR_BACK_COLOR
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	_bar_text = Label.new()
	_bar_text.add_theme_color_override("font_color", Color.BLACK)
	_bar_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_child(_bar_text)
	box.add_child(_bar)
	add_child(box)

	# Banner for "Storm level 3".
	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 40)
	_banner.add_theme_color_override("font_color", Color.WHITE)
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 90)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	add_child(_banner)

	# Ending panel.
	_ending = PanelContainer.new()
	_ending.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_ending.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ending.grow_vertical = Control.GROW_DIRECTION_BOTH
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	_ending.add_child(margin)
	var lines := VBoxContainer.new()
	margin.add_child(lines)
	_ending_title = Label.new()
	_ending_title.add_theme_font_size_override("font_size", 44)
	_ending_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_ending_title)
	_ending_body = Label.new()
	_ending_body.add_theme_font_size_override("font_size", 22)
	_ending_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_ending_body)
	var again := Label.new()
	again.text = Tuning.TEXT_PLAY_AGAIN
	again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(again)
	_ending.visible = false
	add_child(_ending)


func _label(at: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.BLACK)
	label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.7))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	return label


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
	_bar_text.text = bar_text(water_danger, litres)
	_status.text = "Storm level %d of %d      Time %s" % [storm_level, Tuning.STORM_MAX_LEVEL, time_text(seconds)]
	_details.text = details
	_jesus.text = jesus_text
	_compass.wave_direction = wave_direction
	_compass.bow_direction = bow_direction
	_compass.queue_redraw()
	_compass_text.text = "Bow is %.0f degrees off the waves" % absf(rad_to_deg(heading_error))
	var strength := flash_strength(danger)
	_flash_style.border_color = Color(1, 0, 0, strength * (0.55 + 0.45 * sin(_clock * (6.0 + 10.0 * strength))))


func show_banner(text: String) -> void:
	_banner.text = text
	_banner.visible = true
	_banner_left = 2.5


func show_ending(title: String, body: String) -> void:
	_ending_title.text = title
	_ending_body.text = body
	_ending.visible = true
	_flash_style.border_color = Color(1, 0, 0, 0)


func ending_text() -> String:
	return _ending_title.text + "\n" + _ending_body.text if _ending.visible else ""


func set_details_visible(shown: bool) -> void:
	_details.visible = shown


func _process(delta: float) -> void:
	_clock += delta
	if _banner_left > 0.0:
		_banner_left -= delta
		if _banner_left <= 0.0:
			_banner.visible = false
