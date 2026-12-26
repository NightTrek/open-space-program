shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 bench_position;

void vertex() {
	bench_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float noise_at(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float box_light(vec2 p, vec2 extent, float penumbra) {
	vec2 gap = abs(p) - extent;
	return 1.0 - smoothstep(-penumbra, penumbra, max(gap.x, gap.y));
}

float line(float value, float width) {
	return 1.0 - smoothstep(width, width + max(0.0001, fwidth(value)), abs(value));
}

// Curved glass over blackened aperture stops. The concentric films and
// off-axis reflection of the stop are distinct from the moving index.
vec3 objective(vec2 uv, vec3 mirror, bool finder) {
	vec3 film = finder ? vec3(1.0,0.54,0.12) : vec3(0.08,0.81,0.93);
	vec3 violet = finder ? vec3(1.0,0.15,0.034) : vec3(0.36,0.14,0.95);
	float edge = length(uv);
	vec2 iris = uv + vec2(0.11,0.004);
	float radius = length(iris);
	float angle = radius == 0.0 ? 0.0 : atan(iris.y,iris.x);
	float blade = fract(11.0 * (angle / TAU - radius * 0.39));
	float diffuse = 0.55 - 0.33*uv.x - 0.44*uv.y;
	float pupil = radius * cos(mod(angle, TAU/11.0) - PI / 11.0);
	float open = smoothstep(0.415,0.438,pupil);
	vec3 glass = vec3(0.011,0.023,0.042);
	glass += film * (0.13+0.21*blade) * diffuse * open * (1.0 - smoothstep(0.56,0.63,radius));
	glass += 0.02 * violet * open;
	glass += film * diffuse * (0.32*line(pupil - 0.44,0.003) + 0.66*line(radius - 0.60,0.007));
	glass += film * diffuse * (0.34*line(radius - 0.65,0.01) + 0.23*line(radius - 0.71,0.003));
	glass += violet * (0.31*line(radius - 0.68,0.004) + 0.23*smoothstep(0.4,0.89,edge));
	glass += film * diffuse * 0.74 * smoothstep(0.48,0.89,edge);
	glass *= 1.0 - 0.68 * smoothstep(0.81,0.96,edge);
	glass += film * (0.33*line(edge - 0.88,0.0025) + 0.08*line(edge-0.94,0.001));
	vec2 ray = mirror.xy;
	float upper = smoothstep(-0.15,0.83,ray.y);
	glass += vec3(0.06,0.13,0.25) * upper;
	vec2 panel = mat2(vec2(0.92,0.39),vec2(-0.39,0.92)) * ray;
	float strip = box_light(panel-vec2(-0.61,0.17), vec2(0.147,0.060), 0.024);
	strip *= 1.0 - 0.92 * line(panel.x + 0.61,0.013);
	glass += strip * vec3(0.85,0.98,1.10);
	glass += 0.31 * box_light(panel-vec2(-0.57,0.15),vec2(0.19,0.11),0.32) * film;
	glass += box_light(ray-vec2(0.24,-0.10), vec2(0.036,0.28), 0.023) * film;
	glass += 0.43 * box_light(ray-vec2(-0.29,-0.69), vec2(0.15,0.025), 0.032) * violet;
	glass += 0.37 * box_light(panel-vec2(-0.2,-0.16), vec2(0.081,0.035), 0.029) * film;
	glass += vec3(0.82,0.97,1.0) * (1.0-smoothstep(0.037,0.065,length(ray-vec2(-0.41,0.12))));
	return glass;
}

float shadow(vec3 point, vec3 normal, vec3 centre, float r) {
	vec3 v = centre - point;
	float d = max(dot(v,v), 1.0);
	float cosine = clamp(dot(normal, v) * inversesqrt(d),0.0,1.0);
	return cosine * min(1.0,r*r/d);
}

float obscurance(vec3 p, vec3 n) {
	float cast = 0.65*shadow(p,n,vec3(-26,279,78),63.0);
	cast += 0.6*shadow(p,n,vec3(61,294,74),23.0);
	cast += 0.54*shadow(p,n,vec3(0,265,0),92.0);
	cast += 0.78*shadow(p,n,vec3(0,129,0),81.0);
	cast += 0.7*shadow(p,n,vec3(0,64,0),64.0);
	cast += 0.66*shadow(p,n,vec3(124,239,0),49.0);
	cast += 0.66*shadow(p,n,vec3(-124,239,0),49.0);
	cast += 0.51*shadow(p,n,vec3(0,382,-6),30.0);
	cast += 0.51*shadow(p,n,vec3(-95,384,13),21.0);
	return max(0.28, 1.0 - cast);
}

vec3 bench(vec2 screen, vec3 point) {
	vec2 off = screen - vec2(0.37,0.38);
	float beam = exp(-dot(off,off)*6.8);
	vec3 light = vec3(0.013,0.031,0.049) + beam * vec3(0.12,0.21,0.24);
	float r = length(point.xz);
	float pool = exp(-pow(r / 230.0, 2.0));
	float contact = smoothstep(67.0,152.0,r);
	float foot = 0.0;
	for (int i=0; i<3; i++) {
		float az = float(i) * TAU / 3.0 + 1.12;
		foot += exp(-pow(length(point.xz - vec2(sin(az),cos(az))*90.0)/29.0, 2.0));
	}
	float line_up = line(r - 146.0, 0.72) + 0.7*line(r-152.0,0.37);
	light += vec3(0.045,0.065,0.070)*line_up;
	return (light + vec3(0.16,0.22,0.26)*pool*contact)*(1.0 - min(foot,0.94));
}

void fragment() {
	vec3 base = COLOR.rgb;
	int finish = int(UV.x + 0.5);
	vec3 mirror = reflect(-VIEW, NORMAL);
	float grain = noise_at(FRAGCOORD.xy)-0.5;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	bool metal = finish == 1 || finish == 6 || finish == 8;
	bool dark = finish == 2;
	float rough = dark ? 0.59 : (metal ? 0.30 : 0.44);
	float sheen = dark ? 0.03 : (metal ? 0.27 : 0.095);
	if (finish == 8) {
		float angle = length(UV2) == 0.0 ? 0.0 : atan(UV2.y,UV2.x);
		float grooves = 35.0*angle + UV2.y*0.07;
		base *= 0.82 + 0.18 * cos(grooves) * (1.0 - smoothstep(1.8, 3.3, fwidth(grooves)));
	}
	if (metal) {
		float rings = length(UV2)*11.8;
		base *= 1.0 + 0.055*cos(rings)*(1.0-smoothstep(0.9,3.8,fwidth(rings)));
	}
	// Broad, soft studio reflections on the casing and machined chamfers.
	float key = box_light(mirror.xy - vec2(-0.52,0.45), vec2(0.31,0.21), rough);
	float cool = box_light(mirror.xy - vec2(0.68,0.23), vec2(0.14,0.64), rough*0.55);
	float bottom = box_light(mirror.xy - vec2(-0.04,-0.67), vec2(0.49,0.065), rough*0.65);
	vec3 soft = key*vec3(1.0,0.93,0.79) + cool*vec3(0.51,0.81,1.0) + bottom*vec3(0.42,0.52,0.54);
	soft *= mix(vec3(1.0), base, metal ? 0.67 : 0.0);
	float ao = obscurance(bench_position,(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	ALBEDO = base*(1.0 + grain*0.039)*ao;
	METALLIC = metal ? 0.48 : 0.065;
	ROUGHNESS = rough + grain*0.095;
	EMISSION = (soft * sheen + edge*vec3(0.08,0.16,0.19))*ao;
	if (finish == 3) {
		EMISSION = base*0.71;
	} else if (finish == 4 || finish == 5 || finish == 7) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		METALLIC = 0.0;
		if (finish == 7) {
			EMISSION = bench(SCREEN_UV, bench_position) + grain*0.012;
			ALBEDO = vec3(0.05,0.08,0.12)*(1.0 - smoothstep(90.0,345.0,length(bench_position)));
		} else {
			EMISSION = objective(UV2, mirror, finish == 5);
		}
	}
}
