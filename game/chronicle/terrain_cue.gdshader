shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Plane spans -1.05 to +1.05 times the existing gameplay radius.
uniform int kind = 0;
uniform bool boundary = true;
uniform float phase = 0.0;

float glitter(vec2 p) {
	vec2 cell = floor(p);
	vec2 d = fract(p) - vec2(0.46, 0.55);
	float pick = fract(sin(dot(cell, vec2(35.1, 78.7))) * 4131.3);
	return (1.0 - smoothstep(0.034, 0.13, length(d))) * step(0.70, pick);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.10;
	float r = length(p);
	float delta = abs(r - 1.0);
	float line = (1.0 - smoothstep(0.003, 0.017, delta)) * 0.52;
	if (!boundary) {
		line = 0.0;
	}
	vec3 pigment = vec3(0.73, 0.87, 0.82);
	float fill = 0.0;
	if (kind == 0 || kind == 3) {
		float ripple = sin(p.y * 28.0 + cos(p.x * 6.0 + phase) * 0.57);
		float breaks = smoothstep(0.23, 0.88, sin(p.x * 19.0 + p.y * 9.0 + phase));
		fill = smoothstep(0.94, 1.0, ripple) * breaks * 0.24;
	} else if (kind == 1) {
		vec2 g = p * 6.2 + vec2(phase, 0.0);
		vec2 local = fract(g) - 0.5;
		float tuft = 1.0 - smoothstep(0.02, 0.095, abs(abs(local.x) + local.y * 0.64));
		tuft *= (1.0 - smoothstep(0.11, 0.25, abs(local.y))) * step(0.56, sin(dot(floor(g), vec2(31.1, 78.3))));
		pigment = mix(vec3(0.60, 0.87, 0.65), vec3(0.21, 0.37, 0.23), tuft * 0.75);
		fill = tuft * 0.48 + glitter(g * 1.43) * 0.54;
		if (boundary) {
			fill = 0.0;
		}
	} else {
		vec2 q = p * mat2(vec2(cos(phase), sin(phase)), vec2(-sin(phase), cos(phase)));
		float crack = abs(q.x + 0.27 * q.y + 0.069 * sin(q.y * 21.0));
		float jog = abs(q.x - 0.52 * q.y + 0.22 + 0.042 * cos(q.y * 28.0));
		float branch = abs(q.x + 0.89 * q.y - 0.12 + 0.041 * sin(q.x * 23.0));
		float fractures = min(crack, min(jog + max(0.0, q.y) * 0.50, branch + max(0.0, -q.y - 0.16) * 0.47));
		fill = (1.0 - smoothstep(0.010, 0.029, fractures)) * 0.48;
		pigment = mix(vec3(0.84, 0.95, 1.0), vec3(0.23, 0.42, 0.54), fill);
	}
	ALBEDO = pigment;
	ALPHA = max(line, fill * (1.0 - smoothstep(0.76, 0.97, r)));
}
