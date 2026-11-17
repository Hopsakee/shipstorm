extends Node3D
## Something heavy that lies in the ship and presses down where it lies:
## the barrel and the sleeping Jesus. The ship feels its weight at its spot.

## Mass in kilograms.
var mass := 0.0
## Height of its centre of mass above the floor it lies on, in metres.
var center_height := 0.0


## The point, in the ship's own directions, where its weight acts.
func center_of_mass_local() -> Vector3:
	return position + Vector3(0.0, center_height, 0.0)
