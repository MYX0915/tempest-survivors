shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D art : source_color, filter_nearest, repeat_disable;
uniform vec4 mist_shadow : source_color = vec4(0.57, 0.70, 0.74, 1.0);
uniform vec4 mist_highlight : source_color = vec4(0.95, 0.99, 1.0, 1.0);

void fragment() {
	vec4 ink = texture(art, UV);
	float tone = smoothstep(0.055, 0.50, dot(ink.rgb, vec3(0.2126, 0.7152, 0.0722)));
	ALBEDO = mix(mist_shadow.rgb, mist_highlight.rgb, tone);
	ALPHA = ink.a * 0.83;
}
