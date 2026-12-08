shader_type canvas_item;

uniform vec4 cool_ink : source_color;
uniform vec4 map_ink : source_color;

float value_at(vec3 col) {
	return dot(col, vec3(0.213, 0.715, 0.072));
}

void fragment() {
	vec2 uv = UV;
	vec2 step_size = TEXTURE_PIXEL_SIZE * 1.15;
	vec4 source = texture(TEXTURE, uv);
	float value = value_at(source.rgb);
	float lower = min(value_at(texture(TEXTURE, uv - vec2(step_size.x, 0.0)).rgb),
		value_at(texture(TEXTURE, uv - vec2(0.0, step_size.y)).rgb));
	float upper = max(value_at(texture(TEXTURE, uv + vec2(step_size.x, 0.0)).rgb),
		value_at(texture(TEXTURE, uv + vec2(0.0, step_size.y)).rgb));
	float edge = smoothstep(0.062, 0.26, max(abs(value - lower), abs(upper - value)));
	float chroma = max(source.r, max(source.g, source.b)) - min(source.r, min(source.g, source.b));
	float luminous = smoothstep(0.34, 0.83, value) * smoothstep(0.12, 0.48, chroma);
	float plate = floor(value * 9.0 + 0.5) / 9.0;
	vec3 ink = mix(cool_ink.rgb, map_ink.rgb, clamp(plate * 1.28 + 0.12, 0.0, 1.0));
	vec3 printed = mix(source.rgb, ink * 0.54 + source.rgb * 0.60, 0.52 * (1.0 - luminous));
	printed += (plate - value) * 0.16 * (1.0 - luminous);
	printed = mix(printed, cool_ink.rgb * 0.8, edge * 0.38 * (1.0 - luminous));
	float hall = smoothstep(0.27, 0.69, length((uv - vec2(0.5, 0.47)) * vec2(1.0, 0.91)));
	COLOR = vec4(max(printed * (1.0 - hall * 0.15), vec3(0.0)), source.a);
}
