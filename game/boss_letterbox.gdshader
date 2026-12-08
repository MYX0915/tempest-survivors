shader_type canvas_item;
render_mode unshaded;

uniform float strength : hint_range(0.0, 1.0);

void fragment() {
	float edge = min(UV.y, 1.0 - UV.y);
	float opacity = edge < 0.065 * strength ? 0.56 : 0.22;
	COLOR = vec4(0.06, 0.055, 0.09, opacity * strength);
}
