shader_type spatial;
render_mode diffuse_burley;

uniform float mesh_radius = 1.0;
uniform bool natural_shore = false;
uniform vec3 outline = vec3(0.0);
varying vec2 basin;
varying vec2 world_xz;

void vertex() {
	basin = VERTEX.xz / mesh_radius;
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float angle = atan(basin.y, basin.x);
	float distance_to_center = length(basin);
	float edge = distance_to_center + sin(angle * 5.0) * 0.027 + sin(angle * 9.0 + 1.2) * 0.015;
	if (natural_shore) {
		float lobes = 0.115 * cos(angle * 2.0 + outline.x) + 0.093 * sin(angle * 3.0 + outline.y);
		float grain = 0.035 * cos(angle * 7.0 + outline.x);
		float shore = max(1.025, 1.24 + (lobes + grain) * outline.z);
		// Deform the shallows; the inner core is still water at the original location.
		edge = distance_to_center / shore;
	}
	if (edge > 0.987) {
		discard;
	}
	float soil = smoothstep(0.66, 0.91, edge);
	float silt = smoothstep(0.32, 0.78, edge) - soil * 0.36;
	float edge_glint = (1.0 - smoothstep(0.01, 0.044, abs(edge - 0.705)));
	edge_glint *= smoothstep(0.62, 1.0, cos(angle + 2.3));
	float fleck = fract(sin(dot(floor(world_xz * 23.0), vec2(28.72, 51.29))) * 43758.5);
	vec3 water = mix(vec3(0.18, 0.19, 0.128), vec3(0.27, 0.257, 0.167), silt);
	vec3 mud = vec3(0.34, 0.298, 0.182) * mix(0.88, 1.08, fleck);
	ALBEDO = mix(water, mud, soil) + vec3(0.139, 0.123, 0.083) * edge_glint;
	ROUGHNESS = mix(0.29, 0.95, soil);
	SPECULAR = mix(0.33, 0.12, soil);
	ALPHA = 1.0 - smoothstep(0.84, 0.987, edge);
}
