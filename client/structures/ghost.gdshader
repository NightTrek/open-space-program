shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;
varying vec3 local_p;
void vertex() {
	local_p = VERTEX;
}
void fragment() {
	float rim = pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),2.1);
	float stripe = smoothstep(0.91,0.98,fract(local_p.y*6.1+local_p.x*0.42));
	ALBEDO = vec3(0.055,0.887,0.768)*(0.59+0.35*COLOR.r+stripe*0.19) + rim*0.53;
	ALPHA = 0.59 + stripe*0.16 + rim*0.23;
}
