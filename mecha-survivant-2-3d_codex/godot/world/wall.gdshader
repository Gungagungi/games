shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
global uniform float city_day;
varying vec3 pos;
varying vec3 axis;
varying vec2 face;

void vertex() {
	// Les colonnes décoratives au-dessus des murs ne participent pas
	// aux collisions. Les rétracter près de la caméra libère le réticule.
	float height = length(MODEL_MATRIX[1].xyz);
	if (height > 6.0 && height < 9.0 && MODEL_MATRIX[3].y < 8.0) {
		float dist = distance(CAMERA_POSITION_WORLD.xz,MODEL_MATRIX[3].xz);
		VERTEX.y = mix(.5,VERTEX.y,smoothstep(9.5,14.0,dist));
	}
	pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = abs(normalize((MODEL_MATRIX * vec4(NORMAL,0.)).xyz));
	face = UV;
}
float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(.1031,.103,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void fragment() {
	vec3 cyan = vec3(.035,.68,1.0);
	vec3 black = vec3(.018,.026,.046);
	vec2 p = vec2(axis.x > .5 ? pos.z : pos.x, pos.y);
	float glow = 0.;
	if (axis.y < .5) {
		bool tower = pos.y > 8.1;
		vec2 grid = p / (tower ? vec2(1.72,2.65) : vec2(2.,2.15));
		vec2 cell = floor(grid);
		float key = hash(cell + floor(vec2(pos.x+pos.z-p.x+0.173,0.0))*0.73);
		vec2 uv = abs(fract(grid)-.5);
		vec2 aa = clamp(fwidth(grid),vec2(.008),vec2(.22));
		vec2 pane = 1.-smoothstep(vec2(.31,.194)-aa,vec2(.31,.194)+aa,uv);
		float window = pane.x*pane.y;
		float on = smoothstep(.44,.55,key+.06*sin(TIME*.7+key*90.+cell.y));
		float trim = tower ? step(.981,face.y)*.65 + step(.979,face.x)*.45 : 0.;
		if (!tower) {
			window *= .38;
			trim = (1.-smoothstep(.02,.045,abs(pos.y-.29)))*.32;
		}
		black += vec3(.014,.028,.055)*window;
		glow = window*(.055+on*(.28+.5*key))+trim;
		cyan = mix(vec3(.035,.32,1.),vec3(.1,.91,1.),hash(vec2(cell.y,7.)));
	}
	ALBEDO = black;
	ROUGHNESS = .38;
	METALLIC = .44;
	EMISSION = cyan*glow*mix(1.32,.82,city_day);
}
