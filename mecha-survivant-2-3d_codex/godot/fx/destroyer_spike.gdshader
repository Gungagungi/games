shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

uniform vec3 offset;
varying float height;
varying vec2 side;

void vertex() {
	height = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	side = VERTEX.xz;
	// La dérivée reste nulle à la base, même à la courbure maximale.
	VERTEX += offset * height * height * height;
}

void fragment() {
	float angle = atan(side.y, side.x + 0.00001);
	float ridge = cos(angle * 4.0);
	float seam = smoothstep(0.80, 0.94, ridge);
	float chevron = height + 0.032 * ridge;
	float band = step(0.13, chevron) * (1.0-step(0.18,chevron));
	float gold = max(max(seam,band),smoothstep(0.87,0.89,height));
	ALBEDO = mix(vec3(0.013,0.011,0.025)+0.028*abs(ridge),vec3(1.7,1.31,0.015),gold);
}
