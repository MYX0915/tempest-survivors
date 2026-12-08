shader_type canvas_item;
render_mode unshaded;

uniform vec4 tint : source_color = vec4(1.0);
uniform float clock = 0.0;
uniform vec2 heading = vec2(0.16, 0.95);
uniform float density = 1.0;
varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec2 lane = fract(UV * vec2(2.7, 2.0) * density - clock * heading);
	vec4 rain = texture(TEXTURE, lane);
	float edge = smoothstep(0.01, 0.12, min(lane.x,1.0-lane.x)) *
		smoothstep(0.01, 0.10, min(lane.y,1.0-lane.y));
	COLOR = vec4(mix(rain.rgb, tint.rgb, 0.40), smoothstep(0.22,0.73,rain.a) * tint.a * item_tint.a * edge);
}
