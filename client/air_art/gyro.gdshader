shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float pitch_deg;

void fragment() {
	vec2 p = vec2(UV.x-0.5,0.5-UV.y)*2.0;
	if (dot(p,p) > 1.0) discard;
	float level = p.y * 45.0 + pitch_deg;
	vec3 face = mix(vec3(0.62,0.295,0.11),vec3(0.055,0.428,0.678),smoothstep(-0.56,0.56,level));
	float rung = abs(mod(level+5.0,10.0)-5.0);
	float width = (abs(mod(level+10.0,20.0)-10.0) < 2.0) ? 0.38 : 0.23;
	float ladder = (1.0 - smoothstep(0.24,0.95,rung)) * (1.0 - smoothstep(width,width+0.02,abs(p.x)));
	float horizon = 1.0 - smoothstep(0.67,1.43,abs(level));
	ALBEDO = mix(face,vec3(1.0),max(ladder,horizon));
}
