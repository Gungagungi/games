shader_type spatial;
render_mode unshaded;

varying vec3 world_normal;

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 normal = normalize(world_normal);
	float light = smoothstep(-0.75, 0.85, dot(normal, normalize(vec3(-0.32, 0.92, 0.23))));
	ALBEDO = mix(vec3(0.67, 0.73, 0.88), vec3(1.0, 0.97, 0.94), light);
}
