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

// Each periodic detail fades before its pitch falls below two pixels.
// This also keeps small fittings and distant cooling tubes from sparkling.
float turned(float cycles) {
	return cos(TAU * cycles) * (1.0 - smoothstep(0.16, 0.49, fwidth(cycles)));
}

void fragment() {
	vec3 base = COLOR.rgb;
	float brightness = dot(base,vec3(0.23,0.65,0.12));
	float saturation = max(base.r,max(base.g,base.b))-min(base.r,min(base.g,base.b));
	float glass = (1.0 - smoothstep(0.15,0.30,brightness))*step(0.05,base.b-base.r);
	float alloy = (1.0-smoothstep(0.53,0.83,brightness)) * (1.0-smoothstep(0.12,0.28,saturation));
	float dust = 0.5 + 0.25 * turned(217.0 * local_p.y) + 0.25 * turned(163.0 * (local_p.z + local_p.x));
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

	// Alpha is a material tag on opaque propulsion meshes. Bell UVs run
	// continuously around the jacket and from the throat to the lip.
	if (COLOR.a < 0.95) {
		float u = UV.x;
		float t = UV.y;
		float grain = turned(t * 233.0 + 0.065 * sin(u * TAU * 8.0));
		float sheen = 0.85;
		float metal = 0.74;
		float rough = 0.35;
		vec3 finish = base;
		if (COLOR.a < 0.22) {
			// A dark throat, heat-tinted inner wall and a burnished rim.
			float heat = smoothstep(0.02, 0.99, t);
			finish *= mix(vec3(0.12,0.12,0.16), vec3(1.0,0.97,1.02), heat);
			finish *= 0.94 + 0.032 * turned(u * 73.0) + 0.024 * grain;
			rough = 0.69 - 0.14 * heat;
			sheen = 0.14 * heat;
			metal = 0.26;
		} else if (COLOR.a < 0.38) {
			// Carbon winding on the radiatively cooled extension.
			float twill = turned(64.0 * u + 91.0 * t) * turned(64.0 * u - 91.0 * t);
			finish *= 0.91 + 0.038 * grain + 0.115 * twill + 0.05 * turned(t * 42.0);
			sheen = 0.43;
			metal = 0.18;
			rough = 0.56 + 0.037 * twill;
		} else if (COLOR.a < 0.53) {
			float ribs = turned(u * 132.0);
			float weld = turned(t * 27.0);
			finish *= (0.87 + 0.076 * ribs + 0.033 * grain + 0.025 * weld);
			finish *= mix(vec3(0.66,0.54,0.44), vec3(1.0), smoothstep(0.0, 0.31, t));
			rough = 0.39 + 0.06 * ribs - 0.028 * weld;
		} else if (COLOR.a < 0.68) {
			finish *= 0.89 + 0.06 * dust;
		} else {
			// Insulation blankets. Shallow pressed seams catch grazing light.
			float folds = turned(9.0 * u + 0.18 * sin(36.0 * t)) + turned(6.0 * t + 0.27 * sin(u * 19.0));
			finish *= 0.94 + 0.019 * folds;
			rough = 0.49 - 0.028 * folds;
			sheen = 0.48;
			metal = 0.38;
		}
		// Broad soft boxes on opposite sides of the workshop. No baked
		// lighting, noise map, transparency or additional draw pass.
		float studio = 0.27 * smoothstep(0.40, 0.95, r.y) + 0.51 * lights;
		studio += 0.50 * (1.0 - smoothstep(0.055, 0.34, abs(r.x + 0.47)));
		ALBEDO = mix(finish, tint, picked * 0.4) * (1.0 - 0.57 * disabled);
		METALLIC = metal;
		ROUGHNESS = rough;
		SPECULAR = 0.39;
		EMISSION = sheen * (indoor * studio * vec3(0.38,0.39,0.41) + vec3(0.095) * rim);
		EMISSION += picked * ink * (0.05 + 0.68 * rim);
	}
}
