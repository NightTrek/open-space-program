shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Light response for satin enamel, dark glass and brushed metal. Selection
// is a grazing-angle highlight, retaining the underlying livery at the centre.
uniform vec3 ink : source_color = vec3(0.20, 1.0, 0.82);
uniform float picked = 0.0;
uniform float disabled = 0.0;
uniform float indoor = 0.0;
varying vec3 local_p;

void vertex() {
	local_p = VERTEX;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.103, 0.097, 0.113));
	p += dot(p,p.zxy + 31.7);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec3 base = COLOR.rgb;
	float brightness = dot(base,vec3(0.23,0.65,0.12));
	float saturation = max(base.r,max(base.g,base.b))-min(base.r,min(base.g,base.b));
	float glass = (1.0 - smoothstep(0.15,0.30,brightness))*step(0.05,base.b-base.r);
	float alloy = (1.0-smoothstep(0.53,0.83,brightness)) * (1.0-smoothstep(0.12,0.28,saturation));
	float dust = hash(floor(local_p * vec3(119.0,230.0,121.0)));
	float rim = pow(1.0 - max(0.0, dot(NORMAL,VIEW)), 3.8);
	vec3 r = reflect(-VIEW,NORMAL);
	float lights = smoothstep(0.71,0.82,r.x)-smoothstep(0.83,0.91,r.x);
	lights += 0.45 * (smoothstep(-0.88,-0.83,r.x)-smoothstep(-0.8,-0.68,r.x));
	float canopy = (smoothstep(0.12,0.25,r.y)-smoothstep(0.34,0.92,r.y));
	vec3 reflection = vec3(0.50,0.76,1.0) * (rim*0.17+indoor*lights*0.105) * (1.0+0.38*alloy);
	reflection += vec3(0.23,0.65,0.88) * glass * (0.25*canopy + 0.22*lights + 0.34*rim);
	vec3 tint = mix(base, base * (0.13+0.87*ink), picked*0.38*(1.0-smoothstep(0.10,0.26,saturation)));
	ALBEDO = mix(tint,vec3(brightness * 0.50),disabled) * (0.92 + 0.035*dust);
	METALLIC = mix(0.086,0.61,alloy);
	ROUGHNESS = mix(0.365,0.254,alloy) - 0.16 * glass + 0.073*dust;
	// Keep the copper plumbing and identifiers legible under selection.
	float copper = smoothstep(0.23,0.5,base.r-base.b);
	EMISSION = reflection + picked * ink * (0.074 + 0.84 * rim)*(1.0-0.64*copper);
	EMISSION += indoor * copper * vec3(0.115,0.048,0.018);
	if (base.g > 0.95 && base.b > 0.92 && base.r < 0.72) {
		EMISSION += base * 0.62;
	}
}
