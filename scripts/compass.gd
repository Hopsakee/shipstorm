extends Control
## Looks only: a small dial that shows which way the waves travel (the blue
## arrow) and how the ship lies to them (the brown ship shape, bow marked).
## The ship is safest with its bow pointing straight into the arrow.

const Tuning = preload("res://scripts/tuning.gd")

## How far the bow points away from "straight into the waves", in radians.
var heading_error := 0.0


func _draw() -> void:
	var middle := size * 0.5
	var radius := minf(size.x, size.y) * 0.5
	draw_circle(middle, radius, Tuning.BAR_BACK_COLOR)
	# Waves travel down the screen (towards the camera): arrow from top to bottom.
	var top := middle + Vector2(0, -radius * 0.9)
	var bottom := middle + Vector2(0, radius * 0.9)
	draw_line(top, bottom, Tuning.BAR_COLOR, 3.0)
	draw_line(bottom, bottom + Vector2(-7, -10), Tuning.BAR_COLOR, 3.0)
	draw_line(bottom, bottom + Vector2(7, -10), Tuning.BAR_COLOR, 3.0)
	# The ship seen from above. Bow into the waves = bow up the screen.
	var turn := -heading_error
	var bow := middle + Vector2(0, -radius * 0.6).rotated(turn)
	var stern_left := middle + Vector2(-radius * 0.22, radius * 0.5).rotated(turn)
	var stern_right := middle + Vector2(radius * 0.22, radius * 0.5).rotated(turn)
	draw_colored_polygon(PackedVector2Array([bow, stern_right, stern_left]), Tuning.WHEEL_COLOR)
