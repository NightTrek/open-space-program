shader_type canvas_item;
render_mode unshaded;
uniform int remote = 0;

// Common tangent frame for the launch deck, sea, high-altitude cloudscape and limb.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float height_m;
uniform float clock_s;
uniform float turn;
uniform float bearing;
uniform float view_zoom = 1.0;
uniform float horizon_offset;

float field(vec2 p) {
	return texture(weather, p).r;
}

float stars(vec2 p) {
	vec2 cell = floor(p);
	vec3 x = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	x += dot(x, x.yzx + 33.33);
	vec3 r = fract((x.xxy + x.yzz) * x.zyx);
	float d = length(fract(p) - 0.15 - r.xy * 0.7);
	return (1.0 - smoothstep(0.0, 0.11, d)) * smoothstep(0.72, 0.98, r.z);
}

vec3 sky(vec2 p, float orbit, float haze) {
	vec2 sun = vec2(0.26 - bearing * 0.64, -0.25);
	sun.x = mod(sun.x + 2.0, 4.0) - 2.0;
	float sun_dist = length(p - sun);
	float zenith = smoothstep(-0.02, 0.55, -p.y);
	vec3 air = mix(vec3(0.86, 0.9, 0.92), vec3(0.075, 0.32, 0.57), pow(zenith, 0.5));
	air += vec3(0.52, 0.15, 0.0) * exp(-2.2 * sun_dist);
	vec2 stellar = p + vec2(bearing * 0.64 + turn, 0.0);
	vec3 void_color = vec3(0.014, 0.03, 0.068);
	float band = exp(-abs(stellar.y - stellar.x * 0.39 + 0.14) * 7.0);
	void_color += vec3(0.05, 0.08, 0.15) * band * field(stellar * 0.86);
	void_color += vec3(0.80, 0.92, 1.0) * stars(stellar * 64.0);
	void_color += vec3(0.55, 0.63, 0.78) * stars(stellar * 135.0);
	// A moon above the port. The surface turns with the sky instead of the vehicle.
	vec2 moon = (stellar + vec2(0.306, 0.297)) / 0.052;
	float r = dot(moon, moon);
	if (r < 1.0) {
		float light = max(0.0, dot(vec3(moon, sqrt(1.0 - r)), normalize(vec3(0.9, -0.32, 0.37))));
		vec3 rock = vec3(0.90, 0.82, 0.70) * light * (0.50 + field(moon * 0.29) * 0.8);
		void_color = mix(void_color, rock + vec3(0.042, 0.06, 0.105), 1.0 - smoothstep(0.94, 1.0, r));
		air += rock * 0.20;
	}
	vec3 col = mix(air, void_color, orbit * (1.0 - haze));
	vec3 sun_light = vec3(1.0, 0.80, 0.54);
	col += sun_light * (0.4 * exp(-sun_dist * 8.0) + 0.45 * exp(-sun_dist * 27.0));
	col += vec3(1.0, 0.98, 0.85) * (1.0 - smoothstep(0.031, 0.033, sun_dist));
	float cloud_deck = 1.0 - smoothstep(1900.0, 9500.0, height_m);
	if (cloud_deck > 0.0) {
		vec2 layer = p + vec2(bearing * 0.62 - clock_s * 0.00032, height_m * 0.000048);
		vec2 uv = vec2(layer.x * 0.53, layer.y * 1.20);
		float m = field(uv * 0.46 + 0.13) * 0.50 + field(uv) * 0.33 + field(uv * 3.3) * 0.17;
		float t = m + max(0.0, layer.y + 0.32) * 0.31;
		float cloud = smoothstep(0.52, 0.615, t);
		float shade = field(uv + vec2(0.018, -0.024));
		vec3 banks = mix(vec3(0.49, 0.61, 0.74), vec3(1.0, 0.965, 0.906),
			smoothstep(0.13, 0.35, m - shade * 0.55));
		banks += vec3(0.32, 0.15, 0.06) * exp(-sun_dist * 3.6);
		col = mix(col, banks, cloud * cloud_deck * 0.95);
		// Distant basalt pinnacles covered by atmospheric perspective.
		for(int i = 0; i < 2; i++) {
			float k = float(i);
			float longitude = layer.x * (0.93 + 0.34 * k) + 0.49 * k;
			float ridge = field(vec2(longitude * 0.5, 0.2 + k * 0.32));
			float f = pow(max(0.0, ridge - 0.31 - 0.08 * k), 1.32) * (0.185 - k * 0.03);
			float mask = smoothstep(-0.002, 0.001, p.y + f - height_m * 0.00008);
			col = mix(col, mix(vec3(0.41, 0.53, 0.61), vec3(0.20, 0.37, 0.47), k), mask * 0.78);
		}
	}
	return col;
}

vec3 sea(vec2 p) {
	float y = max(p.y, 0.001);
	float z = 0.056 / y;
	vec2 uv = vec2(p.x * z * 2.0 + bearing * 0.81, z * 1.2 + clock_s * 0.002);
	float surf = field(uv);
	float waves = field(uv * vec2(1.8, 3.2) + vec2(clock_s * 0.007, surf * 0.05));
	vec3 col = mix(vec3(0.039, 0.175, 0.269), vec3(0.055, 0.43, 0.52), surf * waves * 1.88);
	col += vec3(0.12, 0.15, 0.14) * smoothstep(0.69, 0.79, waves);
	float spec = abs(p.x + bearing * 0.64 - 0.26 + (surf - 0.5) * 0.21);
	float path = exp(-spec * 8.0) * exp(-y * 2.0);
	col += vec3(1.0, 0.82, 0.58) * path * (0.36 + smoothstep(0.54, 0.68, waves) * 1.2);
	return mix(col, vec3(0.53, 0.68, 0.74), 0.8 * exp(-y * 25.0));
}

vec3 globe(vec2 p, float depth, float space) {
	// Sample a sphere in compressed camera space. Arc coordinates keep the coast
	// foreshortened at grazing incidence and move it with the craft's ground track.
	float z = sqrt(max(0.0, depth * (3.90 - depth)));
	vec2 atlas = vec2(p.x, z) * vec2(0.53, 0.38) * mix(0.27, 1.0, space) + vec2(turn * 0.54 + bearing * 0.4, 0.64);
	float earth = field(atlas * 0.8) * 0.78 + field(atlas * 2.9) * 0.22;
	float land = smoothstep(0.54, 0.562, earth);
	vec3 water = mix(vec3(0.01, 0.085, 0.19), vec3(0.03, 0.45, 0.52),
		smoothstep(0.285, 0.558, earth));
	vec3 terrain = mix(vec3(0.46, 0.46, 0.31), vec3(0.095, 0.245, 0.191), smoothstep(0.56, 0.66, earth));
	vec3 surface = mix(water, terrain, land);
	vec2 cloud_atlas = atlas + vec2(0.73, 0.31 + clock_s * 0.000003);
	vec2 flow = cloud_atlas + 0.11 * vec2(field(atlas * 0.71), field(atlas * 1.24));
	float cloud = field(flow) * 0.66 + field(flow * 3.22) * 0.24 + field(flow * 10.1) * 0.10;
	float shadow = field(flow + vec2(0.004, -0.003));
	surface *= 1.0 - 0.55 * smoothstep(0.48, 0.67, shadow);
	vec3 white = mix(vec3(0.42, 0.61, 0.79), vec3(1.0, 0.97, 0.88),
		smoothstep(-0.07, 0.08, cloud - shadow));
	vec3 world = mix(surface, white, smoothstep(0.451, 0.638, cloud));
	vec3 fog = mix(vec3(0.4, 0.69, 0.86), vec3(0.18, 0.52, 0.82), space);
	world = mix(world, fog, 0.54 * exp(-depth * 6.0) + 0.26 * (1.0 - space));
	world += vec3(0.24, 0.53, 0.81) * exp(-depth * 42.0);
	return world;
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.48)) * vec2(1.6, 1.0) / view_zoom;
	float orbit = smoothstep(6300.0, 59000.0, height_m);
	float ground = smoothstep(900.0, 8500.0, height_m);
	float arc = smoothstep(6500.0, 135000.0, height_m);
	p.y -= horizon_offset + 0.09 * arc;
	float depth = p.y - arc * (1.95 - sqrt(max(0.0, 1.95 * 1.95 - p.x * p.x)));
	vec3 col;
	if (depth < 0.0) {
		col = sky(p, orbit, exp(depth * 32.0) * 0.55);
		col += orbit * vec3(0.08, 0.38, 0.76) * exp(depth * 28.0);
	} else {
		col = ground < 1.0 ? sea(p) : vec3(0.0);
		if (ground > 0.0) {
			col = mix(col, globe(p, depth, arc), ground);
		}
	}
	if (remote != 0) {
		float rim = p.y - (1.35 - sqrt(max(0.0, 1.35 * 1.35 - p.x * p.x)));
		if (rim < 0.0) {
			col = sky(p, 1.0, 0.0);
			col += vec3(0.42, 0.33, 0.23) * exp(rim * 150.0);
		} else {
			vec2 coords = vec2(p.x + bearing + turn * 0.41, sqrt(rim * 1.8)) * vec2(0.83, 0.87);
			float basins = field(coords) + 0.26 * field(coords * 3.7);
			float ridge = abs(basins - 0.60) * 2.3 + 0.22 * field(coords * 19.0);
			float wave = sin(75.0 * ridge + 7.0 * basins);
			vec3 dark = remote == 1 ? vec3(0.16, 0.15, 0.17) : vec3(0.4, 0.12, 0.06);
			vec3 pale = remote == 1 ? vec3(0.87, 0.79, 0.67) : vec3(1.0, 0.71, 0.32);
			col = mix(dark, pale, smoothstep(0.02, 0.57, ridge + wave * 0.06));
			col *= 0.87 + field(coords * 33.0) * 0.23;
			col += 0.25 * pale * exp(-rim * 20.0);
		}
	}
	col *= 1.0 - 0.22 * dot(UV - 0.5, UV - 0.5);
	COLOR = vec4(col, 1.0);
}
