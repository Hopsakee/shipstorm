extends MeshInstance3D
## Looks only: draws the sea surface with the same travelling wave the
## physics uses (see sea.gd), so what you see is what the ship feels. On
## top of that it adds small ripples, lighter crests and foam, which are
## decoration and do not push on the ship.

const Tuning = preload("res://scripts/tuning.gd")

const SHADER := "
shader_type spatial;
render_mode cull_disabled;
uniform float amplitude = 0.0;
uniform float wavelength = 16.0;
uniform vec2 direction = vec2(0.0, 1.0);
uniform float phase = 0.0;
uniform vec4 deep_color : source_color = vec4(0.05, 0.22, 0.42, 1.0);
uniform vec4 crest_color : source_color = vec4(0.2, 0.55, 0.75, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 1.0, 1.0);
varying float crest;
varying vec3 world_place;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = 6.28318530718 / wavelength;
	float angle = k * dot(direction, world.xz) - phase;
	crest = cos(angle);
	float ripple = 0.03 * sin(world.x * 1.7 + TIME * 1.3) + 0.025 * sin(world.z * 2.3 - TIME * 1.7);
	VERTEX.y += amplitude * crest + ripple * (0.4 + amplitude);
	float slope = -amplitude * k * sin(angle);
	vec2 ripple_slope = vec2(0.05 * cos(world.x * 1.7 + TIME * 1.3), 0.057 * cos(world.z * 2.3 - TIME * 1.7));
	NORMAL = normalize(vec3(-slope * direction.x - ripple_slope.x, 1.0, -slope * direction.y - ripple_slope.y));
	world_place = world;
}
void fragment() {
	float height = smoothstep(-1.0, 1.0, crest);
	vec3 water = mix(deep_color.rgb, crest_color.rgb, height);
	// Foam on the crests once the waves are high enough, broken up into streaks.
	float streaks = 0.5 + 0.5 * sin(world_place.x * 3.1 + world_place.z * 1.3 + TIME * 0.8)
		* sin(world_place.z * 2.7 - world_place.x * 0.9 - TIME * 0.6);
	float foam = smoothstep(0.72, 1.0, crest) * clamp(amplitude * 2.5 - 0.3, 0.0, 1.0) * (0.45 + 0.55 * streaks);
	ALBEDO = mix(water, foam_color.rgb, foam * 0.8);
	ALPHA = 0.93;
	ROUGHNESS = mix(0.35, 0.8, foam);
	SPECULAR = 0.3;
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
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_material.set_shader_parameter("wavelength", Tuning.WAVE_LENGTH)
	_material.set_shader_parameter("foam_color", Tuning.FOAM_COLOR)
	material_override = _material


## Shows the sea as it is now. `storm` runs from 0 (fair) to 1 (full storm) and darkens the water.
func show_sea(sea, storm: float) -> void:
	_material.set_shader_parameter("amplitude", sea.amplitude)
	_material.set_shader_parameter("phase", sea.phase)
	_material.set_shader_parameter("direction", sea.direction)
	_material.set_shader_parameter("deep_color", Tuning.SEA_DEEP_COLOR.lerp(Tuning.SEA_STORM_DEEP_COLOR, storm))
	_material.set_shader_parameter("crest_color", Tuning.SEA_CREST_COLOR.lerp(Tuning.SEA_STORM_CREST_COLOR, storm))
