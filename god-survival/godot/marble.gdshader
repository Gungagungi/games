shader_type spatial;

uniform vec4 stone : source_color;
varying vec3 surface_position;
varying float upward;

void vertex() {
	surface_position = VERTEX;
	upward = NORMAL.y;
}

void fragment() {
	vec2 p = surface_position.xz;
	float flow = sin(p.y * 0.73 + sin(p.x * 0.44)) * 0.57;
	flow += sin(p.x * 1.04 - p.y * 0.61) * 0.18;
	float veins = pow(0.5 + 0.5 * sin(p.x * 0.87 + p.y * 1.28 + flow * 3.1), 18.0);
	vec2 edge = abs(fract((p + 2.0) / 4.0) - 0.5) * 4.0;
	float joint = smoothstep(0.012, 0.040, min(edge.x, edge.y));
	float top = step(0.9, upward);
	ALBEDO = stone.rgb * (0.98 - 0.10 * veins) * mix(0.82, 1.0, mix(1.0, joint, top));
	ROUGHNESS = 0.38 + veins * 0.19;
}
