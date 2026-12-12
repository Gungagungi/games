shader_type canvas_item;
render_mode unshaded;
void fragment() {
	float shade=1.-smoothstep(0.34,0.71,UV.x);
	float edge=smoothstep(0.34,0.55,abs(UV.y-0.5));
	COLOR=vec4(0.016,0.038,0.102,0.94*shade+0.48*edge*(1.-shade));
}
