shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D ink : source_color, filter_linear, repeat_disable;
uniform bool tree_shape = false;
uniform bool etched = false;
uniform vec3 stone_tint : source_color = vec3(0.92, 0.88, 0.80);

void vertex() {
	// Use the gameplay camera even when the geometry is drawn into the sun's shadow map.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		MAIN_CAM_INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		MAIN_CAM_INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		MAIN_CAM_INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
		MODEL_MATRIX[3]
	);
}

float flecks(vec2 key) {
	return fract(sin(dot(key, vec2(31.77, 46.19))) * 17317.5);
}

void fragment() {
	vec2 at = UV;
	if (tree_shape) {
		float trunk = smoothstep(0.46, 0.69, at.y) * (1.0 - smoothstep(0.77, 0.91, at.y));
		float roots = smoothstep(0.83, 0.97, at.y);
		at.x = (at.x - 0.5) / (1.0 + trunk * 0.22 - roots * 0.21) + 0.5;
	}
	vec4 pigment = texture(ink, at);
	if (pigment.a < 0.48 || at.x < 0.0 || at.x > 1.0) {
		discard;
	}
	if (tree_shape) {
		ALBEDO = pigment.rgb;
	} else {
		float damp = smoothstep(0.46, 0.98, at.y);
		float patches = smoothstep(0.51, 0.86, flecks(floor(at * vec2(27.0, 23.0))));
		float grain = mix(0.93, 1.06, flecks(floor(at * vec2(134.0, 117.0))));
		vec3 stone = pigment.rgb * stone_tint * grain;
		vec3 moss = stone * vec3(0.73, 0.80, 0.61) + vec3(0.035, 0.047, 0.012);
		float value = dot(stone, vec3(0.213, 0.715, 0.072));
		float shade = 1.0 - smoothstep(0.12, 0.48, value);
		stone += vec3(0.043, 0.027, 0.012) * shade;
		ALBEDO = mix(stone, moss, damp * patches * 0.74);
	}
	if (etched) {
		float value = dot(ALBEDO, vec3(0.213, 0.715, 0.072));
		float cuts = floor(value * 7.0 + 0.5) / 7.0;
		vec3 wash = mix(vec3(0.077, 0.096, 0.112), vec3(0.71, 0.65, 0.49), cuts);
		ALBEDO = clamp(mix(ALBEDO, wash, 0.30) + (cuts - value) * 0.22, vec3(0.0), vec3(1.0));
	}
}
