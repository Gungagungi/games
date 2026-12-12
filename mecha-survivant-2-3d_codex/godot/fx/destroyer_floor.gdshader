shader_type spatial;
render_mode unshaded;
varying vec2 p;
uniform float radius;
void vertex() {
	p = VERTEX.xz;
}
void fragment() {
	vec2 tile = p * 0.62;
	tile.x += mod(floor(tile.y), 2.0) * 0.5;
	vec2 edge = abs(fract(tile)-0.5);
	float seams = smoothstep(0.45,0.5,max(edge.x,edge.y));
	float variation = fract(sin(dot(floor(tile), vec2(15.7,99.5))) * 4375.3);
	float d = abs(length(p)-7.7*radius);
	vec3 stone = vec3(0.083,0.067,0.14)*(0.8+0.35*variation);
	ALBEDO = (stone + vec3(0.44,0.24,0.008)*radius*exp(-1.35*d))*(1.0-0.65*seams);
}
