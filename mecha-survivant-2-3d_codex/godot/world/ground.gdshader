shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D cell_map : filter_nearest;
uniform float cell = 2.;
uniform int cols = 144;
uniform int rows = 88;
global uniform float city_day;
varying vec2 pos;
void vertex() {
	pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment() {
	vec2 grid = pos/cell;
	ivec2 c = clamp(ivec2(floor(grid)),ivec2(0),ivec2(cols-1,rows-1));
	vec4 tile = texelFetch(cell_map,c,0);
	int kind = int(tile.r*255.+.5);
	vec2 f = abs(fract(grid)-.5);
	float gap = max(f.x,f.y);
	float aa = max(fwidth(grid.x),fwidth(grid.y));
	float seam = 1.-smoothstep(.0,.012+aa,.5-gap);
	vec3 base = kind==1 ? vec3(.145,.185,.25) : vec3(.074,.10,.155);
	if(kind==2) base = vec3(.20,.24,.31);
	float inset = step(.41,gap)*step(gap,.43)*step(.27,min(f.x,f.y));
	float panel = (1.-.52*seam-.25*inset)*(1.+tile.g*.14);
	ALBEDO = base*panel;
	float dash = step(.43,f.x)*step(f.x,.46)*step(f.y,.16);
	EMISSION = vec3(.03,.52,.95)*dash*(kind==1 ? .55 : .0)*(1.-smoothstep(.02,.09,aa))*mix(1.,.46,city_day);
	ROUGHNESS = .76;
	METALLIC = .12;
}
