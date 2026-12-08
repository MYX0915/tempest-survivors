shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D art : source_color, filter_nearest, repeat_disable;
uniform sampler2D painted_art : source_color, filter_linear, repeat_disable;
uniform bool paint = false;
uniform bool single_flash = false;
uniform bool single_frozen = false;
uniform vec4 frozen_tint : source_color;
uniform bool woodland_palette = false;
uniform bool etched = false;
uniform vec2 bone_outline = vec2(0.0);

void vertex() {
	if (single_flash || single_frozen) {
		// Use the camera axes, preserving the Sprite3D quad and its world origin.
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]
		);
	}
}

void fragment() {
	vec4 ink = paint ? texture(painted_art, UV) : texture(art, UV);
	if (ink.a < 0.5) {
		if (bone_outline.y == 0.0) {
			discard;
		}
		float near_ink = max(
			max(texture(painted_art, UV + vec2(bone_outline.x, 0.0)).a, texture(painted_art, UV - vec2(bone_outline.x, 0.0)).a),
			max(texture(painted_art, UV + vec2(0.0, bone_outline.y)).a, texture(painted_art, UV - vec2(0.0, bone_outline.y)).a));
		if (near_ink < 0.5) {
			discard;
		}
		ink.rgb = vec3(0.22, 0.16, 0.13);
	} else if (woodland_palette) {
		ink.rgb *= vec3(1.01, 0.97, 0.88);
		if (bone_outline.y > 0.0) {
			float luminance = dot(ink.rgb, vec3(0.213, 0.715, 0.072));
			ink.rgb = mix(ink.rgb, vec3(0.87, 0.84, 0.74), smoothstep(0.28, 0.74, luminance) * 0.31);
		}
	}
	if (etched) {
		float value = dot(ink.rgb, vec3(0.213, 0.715, 0.072));
		float tone = floor(value * 8.0 + 0.5) / 8.0;
		ink.rgb = clamp(ink.rgb + (tone - value) * 0.37 + smoothstep(0.25, 0.59, value) * 0.075, vec3(0.0), vec3(1.0));
	}
	// Instance alpha encodes normal, frozen, or hit flash (0.0, 0.25, 1.0).
	if (single_flash || (!single_frozen && COLOR.a > 0.5)) {
		ALBEDO = paint ? mix(ink.rgb, vec3(1.0, 0.72, 0.58), 0.32) : vec3(1.0);
	} else if (single_frozen || COLOR.a > 0.125) {
		float shade = dot(ink.rgb, vec3(0.2126, 0.7152, 0.0722));
		ALBEDO = frozen_tint.rgb * (0.18 + shade * 0.82);
	} else {
		ALBEDO = ink.rgb * COLOR.rgb;
	}
}
