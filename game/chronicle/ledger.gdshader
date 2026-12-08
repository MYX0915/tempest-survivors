shader_type canvas_item;
void fragment() {
	vec2 p = UV;
	vec2 area = abs(p - 0.5);
	float rim = smoothstep(0.451, 0.46, area.x) * (1.0 - smoothstep(0.46, 0.465, area.x));
	rim += smoothstep(0.437, 0.454, area.y) * (1.0 - smoothstep(0.455, 0.465, area.y));
	float fold = (1.0 - smoothstep(0.0, 0.32, abs(p.x - 0.5)));
	float fiber = fract(sin(dot(floor(p * vec2(285.0, 161.0)), vec2(11.45, 68.15))) * 17931.1);
	vec3 navy = mix(vec3(0.050, 0.083, 0.126), vec3(0.081, 0.131, 0.168), 1.0 - area.y);
	navy *= 0.98 + fiber * 0.045 - fold * 0.10;
	COLOR = vec4(navy + rim * vec3(0.15, 0.111, 0.055), 1.0);
}
