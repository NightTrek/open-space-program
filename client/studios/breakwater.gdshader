shader_type sky;

// Vela's sea and coastal mountains, viewed through the open service doors.
float ridge(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 i = floor(p);
	vec4 s = dot(i,vec2(17.317,91.143))+vec4(0.0,17.317,91.143,108.46);
	vec4 h = fract(sin(s)*34871.229);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

float weather(vec2 p) {
	return 0.53*ridge(p)+0.26*ridge(p*2.15)+0.13*ridge(p*4.32)+0.08*ridge(p*8.83);
}

void sky() {
	vec3 d = EYEDIR;
	// Drop the coast below eye level on the raised service deck.
	d.y += 0.037;
	vec3 sun = normalize(vec3(-0.74,0.31,0.78));
	float h = max(0.0,d.y);
	float glow = max(0.0,dot(sun,d));
	vec3 col = mix(vec3(0.82,0.896,0.91),vec3(0.109,0.385,0.665),smoothstep(0.0,0.68,h));
	vec2 p = d.xz*1.23/(h+0.132);
	float cloud = smoothstep(0.37,0.69,weather(p));
	col = mix(col, vec3(0.92,0.97,1.0), cloud*smoothstep(0.0,0.237,h));
	col += vec3(1.0,0.79,0.49)*pow(glow,24.0)*0.46;
	if (h<0.24) {
		vec2 bearing = normalize(d.xz);
		float far = 0.008+0.163*pow(weather(bearing*6.7),2.38);
		float near = -0.019+0.081*weather(bearing*10.0+1.4);
		vec2 rock = vec2(d.x+d.z*0.58, h);
		float strata = weather(rock*vec2(65.0,49.0));
		float light = weather(bearing*33.0 + vec2(h*14.0, h*5.0));
		vec3 mist = vec3(0.24,0.36,0.383) * (1.0-smoothstep(0.0,0.062,h));
		vec3 stone = vec3(0.332,0.48,0.571)+0.139*strata + 0.19*light + mist*0.52;
		col = mix(col, stone, smoothstep(-0.002,0.002,far-d.y));
		vec3 green = vec3(0.153,0.288,0.31)+0.094*strata+0.061*light+mist*0.33;
		col = mix(col, green, smoothstep(-0.002,0.002,near-d.y));
	}
	if (d.y<0.0) {
		float wave = ridge(d.xz / (0.008 - d.y) * vec2(5.1,10.8));
		col = mix(vec3(0.25,0.594,0.667),vec3(0.066,0.294,0.365),smoothstep(0.0,0.11,-d.y));
		col += (wave-0.44)*0.085 + smoothstep(0.85,1.0,wave)*0.22;
	}
	COLOR = col;
}
