shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

varying vec2 channel;

void vertex() {
	channel = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float bank = abs(UV.x - 0.5) + 0.029 * sin(channel.y * 13.0);
	if (bank > 0.49) {
		discard;
	}
	float crust = smoothstep(0.26, 0.49, bank);
	float currents = sin(channel.x * 11.0 + sin(channel.y * 7.0) * 0.68 + TIME * 0.88);
	float seams = smoothstep(0.83, 0.995, currents) * (1.0 - smoothstep(0.18, 0.40, bank));
	vec3 molten = mix(vec3(0.58, 0.30, 0.19), vec3(0.75, 0.39, 0.20), seams);
	ALBEDO = mix(molten, vec3(0.39, 0.235, 0.158), crust);
	ALPHA = 1.0 - smoothstep(0.385, 0.49, bank);
}
