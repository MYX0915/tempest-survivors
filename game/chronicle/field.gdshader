shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 gutter : source_color;
uniform vec4 pigment : source_color;
uniform vec4 stone : source_color;
uniform int region = 0;
varying vec2 field;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), u.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	field = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = field;
	float wash = noise2(p * 0.43);
	float fibre = noise2(p * 3.4);
	float crosshatch = 1.0 - smoothstep(0.10, 0.28, abs(sin(dot(p, vec2(11.0, 23.0)) + fibre * 3.0)));
	vec3 base = mix(gutter.rgb, pigment.rgb, 0.59 + wash * 0.28);
	float motif = 0.0;
	if (region == 3) {
		vec2 block = p * vec2(0.8, 1.08);
		block.x += 0.5 * mod(floor(block.y), 2.0);
		vec2 tile = floor(block);
		vec2 local = fract(block);
		vec2 seam = abs(local - 0.5);
		float mortar = smoothstep(0.440, 0.485, max(seam.x, seam.y));
		float wear = noise2(p * 1.65 + vec2(7.0, 13.0));
		float stain = smoothstep(0.49, 0.83, noise2(p * 0.72 + vec2(18.1, 9.4)));
		vec3 seam_tint = mix(base, gutter.rgb, 0.45);
		base = mix(base, seam_tint, mortar * (0.20 + wear * 0.14));
		base = mix(base, pigment.rgb * 0.91, stain * 0.22);
		// Sparse corner losses fade into the adjoining stone rather than drawing new tile edges.
		vec2 corner = vec2(step(0.5, hash21(tile + 8.0)), step(0.5, hash21(tile + 17.0)));
		float chip_shape = length((local - corner) * vec2(0.82, 1.30)) + fibre * 0.069;
		float chip = (1.0 - smoothstep(0.09, 0.19, chip_shape)) * step(0.84, hash21(tile));
		base = mix(base, seam_tint, chip * 0.34);
		motif = smoothstep(0.59, 0.93, wear) * 0.060;
	} else if (region == 1) {
		float eddies = sin(p.y * 6.8 + p.x * 1.7 + wash * 6.0);
		motif = smoothstep(0.81, 1.0, eddies) * 0.13;
	} else if (region == 2) {
		float strata = abs(sin(p.x * 1.7 - p.y * 5.0 + wash * 4.3));
		motif = (1.0 - smoothstep(0.03, 0.20, strata)) * 0.10;
	} else {
		vec2 blades = p * vec2(3.8, 3.0);
		vec2 loc = fract(blades) - vec2(0.42, 0.48);
		float stroke = 1.0 - smoothstep(0.034, 0.095, abs(loc.x + loc.y * 0.36));
		stroke *= (1.0 - smoothstep(0.10, 0.31, abs(loc.y))) * step(0.76, hash21(floor(blades)));
		float footpath = abs(p.y + p.x * 0.57 - sin(p.x * 0.20) * 1.8);
		float trail = 1.0 - smoothstep(0.62, 3.50, footpath + (fibre - 0.4) * 0.9);
		float trail_ink = smoothstep(0.52, 0.94, wash) * 0.22;
		base = mix(base, mix(pigment.rgb, stone.rgb, 0.31 + trail_ink), trail * 0.65);
		motif = stroke * (0.20 - trail * 0.12);
	}
	base = mix(base, stone.rgb, motif + smoothstep(0.68, 0.97, fibre) * 0.056);
	ALBEDO = base * (1.0 - crosshatch * 0.09 * (1.0 - wash));
	ROUGHNESS = 0.94;
}
