shader_type canvas_item;
render_mode unshaded;

uniform vec2 center = vec2(0.5);
uniform vec2 radius = vec2(0.2);
uniform vec4 haze : source_color = vec4(0.13, 0.19, 0.30, 0.86);

void fragment() {
	vec2 dist = (UV - center) / radius;
	float band = length(dist);
	float fog = band < 0.9 ? 0.0 : band < 1.0 ? 0.22 : band < 1.12 ? 0.55 : 1.0;
	COLOR = vec4(haze.rgb, haze.a * fog);
}
