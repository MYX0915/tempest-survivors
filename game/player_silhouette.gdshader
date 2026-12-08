shader_type canvas_item;

uniform sampler2D art_texture : source_color, filter_nearest, repeat_disable;
uniform float texels_per_pixel = 1.0;
uniform bool face_left = false;
uniform vec4 outline : source_color = vec4(1.0, 0.929412, 0.717647, 1.0);
varying vec2 art_uv;
varying vec4 tint;

void vertex() {
	vec2 corner = 2.0 * UV - 1.0;
	VERTEX += corner * texels_per_pixel;
	art_uv = UV + corner * TEXTURE_PIXEL_SIZE * texels_per_pixel;
	tint = COLOR;
}

vec4 bounded_sample(vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return vec4(0.0);
	}
	return texture(art_texture, uv);
}

void fragment() {
	vec2 uv = vec2(face_left ? 1.0 - art_uv.x : art_uv.x, art_uv.y);
	vec4 art = bounded_sample(uv);
	if (art.a >= 0.5) {
		COLOR = vec4(art.rgb, 1.0) * tint;
	} else {
		vec2 step_uv = TEXTURE_PIXEL_SIZE * texels_per_pixel;
		float neighbor = max(
			max(bounded_sample(uv + vec2(step_uv.x, 0.0)).a,
				bounded_sample(uv - vec2(step_uv.x, 0.0)).a),
			max(bounded_sample(uv + vec2(0.0, step_uv.y)).a,
				bounded_sample(uv - vec2(0.0, step_uv.y)).a)
		);
		COLOR = neighbor >= 0.5 ? outline : vec4(0.0);
	}
}
