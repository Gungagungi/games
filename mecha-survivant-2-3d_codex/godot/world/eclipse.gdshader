shader_type sky;
uniform float day = 0.0;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float ridge(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(0.0,d.y);
	vec3 sky_col = mix(vec3(1.0,0.43,0.22),vec3(0.44,0.21,0.52),smoothstep(0.0,0.27,h));
	sky_col = mix(sky_col,vec3(0.025,0.055,0.19),smoothstep(0.14,0.62,h));
	vec3 night = mix(vec3(0.23,0.16,0.45),vec3(0.012,0.024,0.10),smoothstep(0.0,0.4,h));
	vec3 noon = mix(vec3(0.88,0.94,1.0),vec3(0.12,0.47,0.92),smoothstep(0.0,0.7,h));
	sky_col = mix(mix(night,noon,day), sky_col, sin(day*3.141593)*0.68);
	vec2 stars = SKY_COORDS * vec2(680.,340.);
	sky_col += (1.0-day)*step(0.982,hash(floor(stars))) * (1.-smoothstep(0.03,0.28,length(fract(stars)-0.5))) * smoothstep(0.1,0.35,h);

	// Les anneaux passent derrière la planète puis devant son hémisphère sud.
	vec3 axis = normalize(vec3(0.40,0.265,-1.0));
	vec3 right = normalize(cross(axis,vec3(0,1,0)));
	vec2 p = vec2(dot(d,right),dot(d,cross(right,axis)));
	p = mat2(vec2(0.94,-0.342),vec2(0.342,0.94))*p;
	float r = length(p);
	float ring = length(p*vec2(1.,5.));
	if(dot(d,axis)>0.) {
		sky_col += vec3(0.85,0.32,0.15)*exp(-24.*abs(r-0.155));
		if(r<0.155) {
			float rim = pow(r/0.155,6.);
			sky_col = vec3(0.13,0.11,0.31)+vec3(0.85,0.35,0.22)*rim*(0.6-3.*p.y)
				+0.07*sin(115.*p.y+3.*sin(p.x*11.));
		}
		if((r>0.155 || p.y<0.) && ring>0.206 && ring<0.35) {
			float band = (ring<0.298 || ring>0.313) ? 0.62 : 0.06;
			sky_col = mix(sky_col,vec3(1.,0.78,0.56),band+0.15*sin(ring*245.));
		}
	}
	sky_col = mix(sky_col, noon, day*0.23);
	vec2 v = normalize(d.xz+vec2(0.00001));
	for(int i=0;i<3;i++) {
		float k=float(i);
		vec2 u=v*10.+k*43.;
		float peak=0.035-0.044*k+ridge(u)*0.115+ridge(u*4.)*0.04+ridge(u*20.)*0.012;
		sky_col=mix(sky_col,mix(vec3(0.56,0.29,0.44),vec3(0.115,0.115,0.25),k*0.5),1.-smoothstep(peak,peak+0.002,d.y));
	}
	COLOR=mix(sky_col,vec3(0.62,0.77,0.95),day*0.4*(1.0-smoothstep(0.,0.17,h)));
}
