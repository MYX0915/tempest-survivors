shader_type canvas_item;
render_mode unshaded;

uniform vec2 center = vec2(240.0, 135.0);
uniform vec2 canvas_size = vec2(480.0, 270.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float global_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 point = floor(UV * canvas_size) + vec2(0.5);
	float radius = mix(18.0, length(canvas_size) * 0.72, progress);
	float edge = abs(length(point - center) - radius);
	float band = (1.0 - smoothstep(2.0, 10.0, edge)) * (1.0 - progress) * 0.22;
	float light = pow(1.0 - progress, 3.0) * 0.12 * global_strength;
	COLOR = vec4(1.0, 0.84, 0.49, max(light, band));
}
