shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

uniform sampler2D ink : source_color, filter_linear, repeat_disable;
uniform float phase = 0.0;
uniform float strength = 1.0;
uniform int flow = 0;
uniform bool face_view = false;

void vertex() {
	if (face_view) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
			INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
			MODEL_MATRIX[3]
		);
	}
}

void fragment() {
	vec2 point = UV - vec2(0.5);
	float clock = phase * 6.283185;
	if (flow == 1) {
		// Flame, rain and sprouting pillars have a vertically traveling shear.
		point.x += sin(UV.y * 12.0 + clock) * (0.013 + 0.029 * (1.0 - UV.y));
	} else if (flow == 2) {
		// Rotational vortices retain an open transparent center.
		float bend = sin(clock * 0.75) * (0.45 - length(point) * 0.55);
		point = mat2(vec2(cos(bend), sin(bend)), vec2(-sin(bend), cos(bend))) * point;
	} else {
		point.y += sin(UV.x * 9.0 - clock) * 0.038;
	}
	vec2 sample_at = point + vec2(0.5);
	vec4 paint = texture(ink, sample_at);
	float inside = step(0.0, sample_at.x) * step(sample_at.x, 1.0) * step(0.0, sample_at.y) * step(sample_at.y, 1.0);
	ALBEDO = paint.rgb * COLOR.rgb * (0.93 + 0.15 * sin(clock + UV.y * 3.0));
	ALPHA = smoothstep(0.18, 0.62, paint.a) * strength * COLOR.a * inside;
}
