// Common cartographic relief for Vela's local chart and the burn desk.
// Both callers bind the same weather field used by terrain.gdshaderinc.
float line(float coordinate) {
	float step_px = max(fwidth(coordinate),0.00001);
	float d = abs(fract(coordinate-0.5)-0.5)/step_px;
	return (1.0-smoothstep(0.05,0.91,d))*(1.0-smoothstep(0.055,0.14,step_px));
}

// A chart generalisation of Vela's broad shelves. These are visual
// contours in body-fixed directions, never heights for surface contact.
float shelves(vec3 n) {
	// Distort on the unit sphere, so coasts join across ±180° and the poles.
	vec3 curl = vec3(texture(weather,0.24*n.yz+0.12).r,
		texture(weather,0.27*n.zx+0.42).r,texture(weather,0.31*n.xy+0.74).r);
	vec3 p = normalize(n + 0.46*(curl-0.5));
	float h = dot(p,normalize(vec3(0.83,0.38,0.41))) - 0.91;
	h = max(h,dot(p,normalize(vec3(0.85,-0.01,0.49))) - 0.947);
	h = max(h,dot(p,normalize(vec3(0.38,0.23,0.87))) - 0.93);
	h = max(h,dot(p,normalize(vec3(0.76,-0.33,-0.64))) - 0.916);
	h = max(h,dot(p,normalize(vec3(0.63,0.06,-0.78))) - 0.946);
	h = max(h,dot(p,normalize(vec3(0.64,-0.74,-0.29))) - 0.974);
	h = max(h,dot(p,normalize(vec3(0.42,0.77,-0.61))) - 0.968);
	h = max(h,dot(p,normalize(vec3(0.33,-0.84,0.45))) - 0.95);
	h = max(h,dot(p,normalize(vec3(-0.48,-0.83,0.12))) - 0.90);
	h = max(h,dot(p,normalize(vec3(-0.56,-0.44,-0.77))) - 0.87);
	h = max(h,dot(p,normalize(vec3(-0.90,0.22,0.34))) - 0.92);
	h = max(h,dot(p,normalize(vec3(-0.26,0.67,0.73))) - 0.884);
	h = max(h,dot(p,normalize(vec3(-0.46,0.77,-0.41))) - 0.961);
	return h - 0.013;
}

// The normal, light and orthographic eye direction are all body-fixed.
vec3 vela_relief(vec3 n, vec3 light_dir, vec3 eye, float planet_radius, bool has_air, bool flat_view) {
	vec3 w = n*n;
	w = w*w*w;
	w /= w.x+w.y+w.z;
	vec3 p = n*planet_radius;
	// Keep the range's geological detail and the launch archipelago clearing.
	// Offset the lowland and highland samples away from the texture's fold.
	float folds = texture(weather,0.32*(n.zy + n.x*vec2(0.63,-0.42)) + vec2(0.19,0.34)).r;
	float bank = rock_noise(p/1130000.0+folds*0.29,w);
	float ridges = rock_noise(p/330000.0+bank*0.22,w);
	float detail = texture(weather,(p.zy + p.x * vec2(0.39,0.23))/84000.0).r;
	float launch = length(p-vec3(0.0,planet_radius,0.0));
	float height = shelves(n) + 0.13*(bank-0.5) + 0.046*(ridges-0.5) + 0.014*(detail-0.5);
	height -= (1.0-smoothstep(15000.0,82000.0,launch))*0.5;
	float aa = clamp(fwidth(height)*0.46,0.001,0.011);
	float shore = smoothstep(-aa,aa,height);
	float shelf = smoothstep(-0.054,0.006,height);
	vec3 sea = mix(vec3(0.014,0.080,0.18),vec3(0.036,0.24,0.40),smoothstep(-0.225,-0.01,height));
	sea = mix(sea,vec3(0.055,0.43,0.52),shelf*shelf);
	float light = dot(n,light_dir);
	if (!flat_view) {
		float shine = max(dot(reflect(-eye,n),light_dir),0.0);
		sea += vec3(0.64,0.73,0.77)*pow(shine,38.0)*0.52;
	}
	vec3 land = mix(vec3(0.29,0.46,0.33),vec3(0.10,0.29,0.24),smoothstep(0.0,0.046,height));
	float ridge = height + 0.09*(folds-0.47) + 0.052*(ridges-0.5);
	land = mix(land,vec3(0.53,0.48,0.36),smoothstep(0.028,0.123,ridge));
	land = mix(land,vec3(0.79,0.85,0.86),smoothstep(0.103,0.141,ridge));
	land *= 0.76 + 0.18*detail + 0.27*ridges;
	vec3 surface = mix(sea,land,shore);
	surface += vec3(0.10,0.081,0.047)*(1.0-smoothstep(0.0,0.012,abs(height)));

	// High weather shears in latitude, independently of the survey relief.
	float twist = 0.17*sin(n.x*9.0) + 0.036*sin(n.x*25.0);
	vec3 front = vec3(n.x,n.y*cos(twist)-n.z*sin(twist),n.z*cos(twist)+n.y*sin(twist));
	front += 0.046*vec3(folds-0.5,bank-0.5,ridges-0.5);
	// Use two oblique projections for weather. Their different axes keep
	// stretched cloud bands from reinforcing each other near the equator.
	vec2 shear = vec2(0.34,-0.27);
	vec2 sky = front.yz + (front.x-1.0)*shear;
	float haze = texture(weather,sky*0.49+0.16).r;
	float wisps = texture(weather,(front.yz+(front.x-1.0)*vec2(-0.23,0.54))*1.62+haze*0.22).r;
	float vapour = haze*0.55+wisps*0.31+detail*0.07+folds*0.07;
	float cloud = smoothstep(0.485,0.70,vapour);
	vec2 toward_sun = light_dir.yz + light_dir.x*shear;
	float shade = texture(weather,(sky+toward_sun*0.024)*0.49+0.16).r;
	if (has_air) {
		float shadow = smoothstep(0.50,0.67,shade*0.65+wisps*0.35);
		surface *= 1.0 - shadow*(flat_view ? 0.09 : 0.24);
		vec3 white = mix(vec3(0.47,0.64,0.78),vec3(0.90,0.94,0.98),smoothstep(-0.1,0.09,haze-shade));
		surface = mix(surface,white,cloud*(flat_view ? 0.19 : 0.79));
	}
	vec3 dark = vec3(0.008,0.026,0.072) + surface*vec3(0.11,0.18,0.24);
	float ports = smoothstep(0.66,0.80,detail) * smoothstep(0.53,0.71,ridges);
	dark += vec3(0.83,0.54,0.24)*shore*ports;
	if (flat_view) dark += surface*0.095;
	vec3 day = surface*(0.38+0.77*sqrt(max(0.0,light)));
	return mix(dark,day,smoothstep(-0.12,0.18,light));
}

vec3 survey_grid(vec3 color, vec2 ll, bool flat_view) {
	float step_ll = 0.5235987756;
	float grid = max(line(ll.x/step_ll),line(ll.y/step_ll));
	if (flat_view) {
		grid += max(line(ll.x*6.0/step_ll),line(ll.y*6.0/step_ll))*0.22;
		float equator = 1.0-smoothstep(0.0,1.3,abs(ll.y)/max(1e-8,fwidth(ll.y)));
		color += vec3(0.24,0.60,0.78)*(grid*0.29+equator*0.26);
	} else {
		color += vec3(0.16,0.26,0.34)*grid*0.13;
	}
	return color;
}

vec3 limb_tint(vec3 planet, float mu, float incidence) {
	float lit = smoothstep(-0.19,0.29,incidence);
	vec3 blue = mix(vec3(0.04,0.10,0.22),vec3(0.31,0.68,0.98),lit);
	return mix(planet,blue,pow(1.0-mu,2.6)*0.89);
}
