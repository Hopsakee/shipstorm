extends MeshInstance3D
## Looks only: draws the sea surface with the same travelling wave the
## physics uses (see sea.gd), so what you see is what the ship feels.

const Tuning = preload("res://scripts/tuning.gd")

const SHADER := "
shader_type spatial;
render_mode cull_disabled;
uniform float amplitude = 0.0;
uniform float wavelength = 16.0;
uniform vec2 direction = vec2(0.0, 1.0);
uniform float phase = 0.0;
uniform vec4 color : source_color = vec4(0.15, 0.4, 0.7, 0.75);
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = 6.28318530718 / wavelength;
	float angle = k * dot(direction, world.xz) - phase;
	VERTEX.y += amplitude * cos(angle);
	float slope = -amplitude * k * sin(angle);
	NORMAL = normalize(vec3(-slope * direction.x, 1.0, -slope * direction.y));
}
void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ROUGHNESS = 0.25;
}
"

var _material := ShaderMaterial.new()


func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(Tuning.WATER_PLANE_SIZE, Tuning.WATER_PLANE_SIZE)
	plane.subdivide_width = Tuning.SEA_MESH_CELLS
	plane.subdivide_depth = Tuning.SEA_MESH_CELLS
	mesh = plane
	position.y = Tuning.WATER_LEVEL
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_material.set_shader_parameter("wavelength", Tuning.WAVE_LENGTH)
	_material.set_shader_parameter("direction", Tuning.WAVE_DIRECTION)
	material_override = _material


## Shows the sea as it is now. `storm` runs from 0 (fair) to 1 (full storm) and darkens the water.
func show_sea(sea, storm: float) -> void:
	_material.set_shader_parameter("amplitude", sea.amplitude)
	_material.set_shader_parameter("phase", sea.phase)
	_material.set_shader_parameter("color", Tuning.WATER_COLOR.lerp(Tuning.SEA_STORM_COLOR, storm))
