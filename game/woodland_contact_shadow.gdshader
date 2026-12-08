shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float weight = 1.0;

void fragment() {
	// The quad begins just behind the feet and extends away from the sun.
	float contact = length((UV - vec2(0.5, 0.30)) / vec2(0.44, 0.24));
	float cast_shape = length((UV - vec2(0.5, 0.57)) / vec2(0.35, 0.40));
	float close_shadow = 1.0 - smoothstep(0.12, 1.0, contact);
	float cast_shadow = 1.0 - smoothstep(0.18, 1.0, cast_shape);
	ALBEDO = vec3(0.13, 0.14, 0.10);
	ALPHA = max(close_shadow * 0.51, cast_shadow * 0.28) * weight;
}
