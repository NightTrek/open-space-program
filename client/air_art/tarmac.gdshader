shader_type spatial;
render_mode diffuse_lambert;
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec2 size_m;
uniform int heading;
uniform int reverse_heading;

float box2(vec2 uv, vec2 extent) {
	vec2 d = abs(uv) - extent;
	vec2 aa = clamp(fwidth(uv)*0.43,vec2(0.007),vec2(1.0));
	vec2 inside = vec2(1.0) - smoothstep(-aa,aa,d);
	return inside.x * inside.y;
}

float stencil(vec2 p, int number) {
	// Seven stencil bars, ordered clockwise from the top then across the middle.
	int mask = 63;
	if (number==1) mask=6;
	if (number==2) mask=91;
	if (number==3) mask=79;
	if (number==4) mask=102;
	if (number==5) mask=109;
	if (number==6) mask=125;
	if (number==7) mask=7;
	if (number==8) mask=127;
	if (number==9) mask=111;
	float result = 0.0;
	for (int i=0;i<7;i++) {
		float x = (i==1 || i==2) ? 2.15 : ((i==4 || i==5) ? -2.15 : 0.0);
		float y = i==0 ? 4.65 : (i==3 ? -4.65 : (i==6 ? 0.0 : (i==1 || i==5 ? 2.32 : -2.32)));
		float bar = box2(p-vec2(x,y),x == 0.0 ? vec2(2.58,0.62) : vec2(0.58,2.1));
		if ((mask & (1<<i)) != 0) result = max(result,bar);
	}
	return result;
}

void fragment() {
	vec2 m = (UV-0.5)*size_m;
	vec2 p = (UV-0.5)*vec2(68.0,520.0);
	if (p.y < 0.0) p = -p;
	float x = abs(p.x);
	float run = 260.0 - p.y;
	float noise = texture(weather,m * 0.069).r;
	float fine = texture(weather,m * 0.71).r;
	float seam = box2(mod(m,vec2(8.5,10.0))-vec2(4.25,5.0),vec2(4.216,4.963));
	float grit = 0.866+0.187*noise+0.119*fine;
	vec3 ground = mix(vec3(0.217,0.266,0.32),vec3(0.156,0.207,0.24),smoothstep(27.5,27.56,x));
	ground *= (0.77+0.23*seam)*grit;
	float tire = exp(-pow(abs(x-1.85)*0.72,2.0)) * (0.61 + 0.33*texture(weather,m * vec2(0.16,0.004)).r);
	ground *= 1.0 - 0.376 * tire * smoothstep(13.0,74.0,run);
	float white = box2(vec2(x-26.0,0.0),vec2(0.331,1.0));
	white += box2(vec2(x,mod(run+6.0,24.0)-12.0),vec2(0.374,6.0)) * smoothstep(47.0,48.0,run);
	white += box2(vec2(x-10.0,run-76.0),vec2(2.92,8.0));
	white += box2(vec2(x-12.0,run-119.0),vec2(1.18,5.6));
	white += box2(vec2(x-15.5,run-119.0),vec2(1.18,5.6));
	white += box2(vec2(x-13.0,run-162.0),vec2(1.19,5.6));
	white += box2(vec2(mod(x,4.0)-2.0,run-16.5),vec2(1.22,7.97)) * step(3.0,x) * step(x,24.0);
	white += box2(vec2(x,run-5.0),vec2(26.0,0.72));
	int mark = UV.y > 0.5 ? heading : reverse_heading;
	white += stencil(vec2(p.x-sign(p.x)*3.59,run-35.0),p.x < 0.0 ? mark / 10 : mark % 10);
	float amber = box2(vec2(x-30.5,0.0),vec2(0.21,1.0));
	amber += box2(vec2(x-32.83,mod(x+run,4.0)-2.0),vec2(1.06,1.0));
	amber += box2(vec2(x-19.0,run-47.0+x*0.68),vec2(4.29,0.56));
	ground = mix(ground,vec3(0.966,0.953,0.893)*grit,min(white,1.0));
	ALBEDO = mix(ground,vec3(1.0,0.592,0.056),min(amber,1.0));
	ROUGHNESS = 0.88;
}
