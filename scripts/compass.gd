extends Control
## Looks only: a small dial that shows which way the waves travel (the blue
## arrow) and how the ship lies to them (the brown ship shape, bow marked).
## The ship is safest with its bow pointing straight into the arrow.

const Tuning = preload("res://scripts/tuning.gd")

## The way the waves travel, as seen on screen (x = right, y = down).
var wave_direction := Vector2.DOWN
## The way the bow points, as seen on screen.
var bow_direction := Vector2.UP


func _draw() -> void:
	var middle := size * 0.5
	var radius := minf(size.x, size.y) * 0.5
	draw_circle(middle, radius, Tuning.BAR_BACK_COLOR)
	# The blue arrow: the way the waves travel.
	var along := wave_direction.normalized()
	var across := along.orthogonal()
	var tail := middle - along * radius * 0.9
	var tip := middle + along * radius * 0.9
	draw_line(tail, tip, Tuning.BAR_COLOR, 3.0)
	draw_line(tip, tip - along * 10.0 + across * 7.0, Tuning.BAR_COLOR, 3.0)
	draw_line(tip, tip - along * 10.0 - across * 7.0, Tuning.BAR_COLOR, 3.0)
	# The ship seen from above, bow at the pointed end. Safest with the bow against the arrow.
	var bow_way := bow_direction.normalized()
	var side := bow_way.orthogonal()
	var bow := middle + bow_way * radius * 0.6
	var stern := middle - bow_way * radius * 0.5
	draw_colored_polygon(PackedVector2Array([bow, stern + side * radius * 0.22,
		stern - side * radius * 0.22]), Tuning.WHEEL_COLOR)
