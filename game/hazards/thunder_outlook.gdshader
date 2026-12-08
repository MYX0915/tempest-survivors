shader_type canvas_item;
render_mode unshaded;

uniform float strength : hint_range(0.0, 1.0);

void fragment() {
	float horizon = pow(1.0 - UV.y, 2.3);
	COLOR = vec4(0.69, 0.79, 1.0, horizon * strength * 0.20);
}
