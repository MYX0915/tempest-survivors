shader_type canvas_item;
render_mode unshaded;

uniform vec4 tint : source_color = vec4(0.75, 0.88, 1.0, 0.32);

void fragment() {
	vec4 sample_color = texture(TEXTURE, UV);
	float intensity = max(sample_color.r, max(sample_color.g, sample_color.b));
	COLOR = vec4(tint.rgb * intensity, sample_color.a * tint.a);
}
