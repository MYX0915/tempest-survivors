shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D woodland_floor : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 world_xz;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(41.79, 73.31))) * 43758.5);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 floor_color = texture(woodland_floor, UV).rgb;
	vec2 grid = world_xz * 3.0;
	vec2 cell = floor(grid);
	float variant = grain(cell);
	vec2 local = fract(grid) - vec2(0.27 + 0.42 * variant, 0.39 + 0.25 * grain(cell + 7.0));
	float blade = 1.0 - smoothstep(0.02, 0.06, abs(local.x + local.y * 0.43));
	blade *= 1.0 - smoothstep(0.12, 0.28, abs(local.y));
	float stone = 1.0 - smoothstep(0.08, 0.17, length(local * vec2(0.76, 1.4)));
	float grass = blade * step(0.86, variant);
	float pebble = stone * step(variant, 0.08);
	floor_color = mix(floor_color, floor_color * vec3(0.60, 0.64, 0.46), grass * 0.40);
	floor_color = mix(floor_color, vec3(0.31, 0.30, 0.24), pebble * 0.25);
	ALBEDO = floor_color;
	ROUGHNESS = 1.0;
}
