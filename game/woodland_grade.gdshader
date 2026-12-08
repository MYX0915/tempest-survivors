shader_type canvas_item;

void fragment() {
	vec4 world = texture(TEXTURE, UV);
	float lightness = dot(world.rgb, vec3(0.213, 0.715, 0.072));
	float shadow = 1.0 - smoothstep(0.10, 0.74, lightness);
	vec3 graded = world.rgb * vec3(1.009, 0.991, 0.965);
	graded += vec3(0.019, 0.012, 0.005) * shadow;
	COLOR = vec4(graded, world.a);
}
