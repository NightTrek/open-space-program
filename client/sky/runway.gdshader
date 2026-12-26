shader_type spatial;
render_mode diffuse_lambert;
uniform float radius_m;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec2 size_m;
uniform float centre_z;
uniform ivec4 digits = ivec4(63, 111, 91, 7);

void vertex() {
	vec2 horizontal = VERTEX.xz + vec2(0.0,centre_z);
	VERTEX.y -= dot(horizontal,horizontal)/(2.0*radius_m);
}

float paint(vec2 p,vec2 dimensions) {
	vec2 edge = clamp(fwidth(p)*0.46,vec2(0.007),vec2(1.0));
	vec2 ink = vec2(1.0)-smoothstep(-edge,edge,abs(p)-dimensions);
	return ink.x * ink.y;
}

float stencil(vec2 p,int mask) {
	float ink = 0.0;
	for(int i=0;i<7;i++) {
		float x = (i==1 || i==2) ? 2.15 : ((i==4 || i==5) ? -2.15 : 0.0);
		float y = i==0 ? 4.65 : (i==3 ? -4.65 : (i==6 ? 0.0 : (i==1 || i==5 ? 2.32 : -2.32)));
		float bar = paint(p-vec2(x,y),x == 0.0 ? vec2(2.58,0.62) : vec2(0.58,2.1));
		if ((mask & (1<<i)) != 0) ink = max(ink,bar);
	}
	return ink;
}

void fragment() {
	vec2 m = (UV-0.5)*size_m;
	vec2 p = (m.y < 0.0) ? -m : m;
	float x = abs(p.x);
	float run = size_m.y*0.5-p.y;
	float noise = texture(weather,m * 0.069).r;
	float fine = texture(weather,m * 0.71).r;
	float seam = paint(mod(m,vec2(8.5,10.0))-vec2(4.25,5.0),vec2(4.216,4.963));
	float grit = 0.856+0.187*noise+0.135*fine;
	vec3 ground = mix(vec3(0.258,0.306,0.34),vec3(0.163,0.223,0.27),smoothstep(27.5,27.56,x));
	ground *= (0.73+0.27*seam)*grit;
	float tire = exp(-pow(abs(x-1.42)*0.97,2.0)) * (0.61 + 0.33*texture(weather,m*vec2(0.16,0.004)).r);
	ground *= 1.0 - 0.376 * tire * smoothstep(13.0,74.0,run);
	float white = paint(vec2(x-26.0,0.0),vec2(0.331,1.0));
	white += paint(vec2(x,mod(run+6.0,24.0)-12.0),vec2(0.374,6.0)) * smoothstep(47.0,48.0,run);
	white += paint(vec2(x-10.0,run-76.0),vec2(2.92,8.0));
	white += paint(vec2(x-12.0,run-119.0),vec2(1.18,5.6));
	white += paint(vec2(x-15.5,run-119.0),vec2(1.18,5.6));
	white += paint(vec2(x-13.0,run-162.0),vec2(1.19,5.6));
	white += paint(vec2(mod(x,4.0)-2.0,run-16.5),vec2(1.22,7.97)) * step(3.0,x) * step(x,24.0);
	white += paint(vec2(x,run-5.0),vec2(26.0,0.72));
	// Read either designation while facing down the strip from its threshold.
	int mask = UV.y > 0.5 ? (p.x < 0.0 ? digits.x : digits.y) : (p.x < 0.0 ? digits.z : digits.w);
	white += stencil(vec2(p.x-sign(p.x)*3.59,run-35.0),mask);
	float amber = paint(vec2(x-30.5,0.0),vec2(0.21,1.0));
	amber += paint(vec2(x-32.83,mod(x+run,4.0)-2.0),vec2(1.06,1.0));
	amber += paint(vec2(x-19.0,run-47.0+x*0.68),vec2(4.29,0.56));
	ground = mix(ground,vec3(0.966,0.953,0.893)*grit,min(white,1.0));
	ALBEDO = mix(ground,vec3(1.0,0.592,0.056),min(amber,1.0));
	ROUGHNESS = 0.88;
}
