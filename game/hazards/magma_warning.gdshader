shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled;

uniform float buildup : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float row = floor(UV.y * 55.0);
	float seam = 0.50 + sin(row * 0.73) * 0.14 + sin(row * 2.1) * 0.045;
	float distance = abs(UV.x - seam);
	float core = 1.0 - step(0.05, distance);
	float ember = 1.0 - smoothstep(0.05, 0.22, distance);
	ALBEDO = mix(vec3(1.0, 0.28, 0.08), vec3(1.0, 0.87, 0.38), core);
	ALPHA = max(core * 0.86, ember * 0.52) * mix(0.55, 1.0, buildup);
}
