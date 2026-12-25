shader_type sky;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec3 sun;
uniform vec2 drift;

float vapor(vec2 p) {
	return texture(weather,p).r * 0.75 + texture(weather,p * 3.41).r * 0.18
		+ texture(weather,p * 8.82).r * 0.07;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(0.0,d.y);
	float glow = max(dot(d,sun),0.0);
	vec3 sky_tint = mix(vec3(0.82,0.924,0.955),vec3(0.111,0.51,0.792),1.0-exp(-6.1*h));
	sky_tint = mix(sky_tint,vec3(0.041,0.215,0.488),smoothstep(0.3,1.0,h));
	sky_tint += vec3(1.0,0.84,0.52) * (0.32*pow(glow,12.0) + 1.37*pow(glow,410.0) + 2.3*smoothstep(0.9997,0.9999,glow));
	vec2 ray = d.xz / max(h,0.016);
	vec2 sheet = (POSITION.xz - drift + ray * max(180.0,1640.0-POSITION.y)) * 0.000061;
	float cirrus = texture(weather,sheet*vec2(0.66,2.7)).r;
	sky_tint = mix(sky_tint,vec3(0.916,0.971,1.0),smoothstep(0.47,0.88,cirrus) * 0.38 * smoothstep(0.02,0.09,h));
	float density = vapor(sheet);
	float rim = vapor(sheet + sun.xz*0.014);
	float opacity = smoothstep(0.489,0.593,density) * smoothstep(0.023,0.099,h);
	float lit = clamp(0.74 + (density-rim)*3.1 - smoothstep(0.56,0.78,density)*0.46,0.0,1.0);
	vec3 cumulus = mix(vec3(0.47,0.626,0.79),vec3(1.055,1.025,0.966),lit);
	COLOR = mix(sky_tint,cumulus,opacity * 0.965);
}
