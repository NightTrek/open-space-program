// All instruments use the same planet-fixed coordinates and seamless
// noise field. The surface is visual only. Flight contact stays spherical.
float rock_noise(vec3 p, vec3 w) {
	return dot(w, vec3(texture(weather,p.yz).r, texture(weather,p.xz).r, texture(weather,p.xy).r));
}

vec3 ocean_colour(vec3 n,vec3 w,float lit,float limb) {
	// Same seeded triplanar coast and launch meridian as the range.
	vec3 p = n*1600000.0;
	float bank = rock_noise(p/1130000.0,w);
	float folds = rock_noise(p/330000.0+bank*0.22,w);
	float detail = rock_noise(p/84000.0,w);
	float height = 0.66*bank + 0.22*folds + 0.12*detail;
	height -= (1.0-smoothstep(15000.0,82000.0,length(p-vec3(0.0,1600000.0,0.0))))*0.5;
	vec3 sea = mix(vec3(0.017,0.079,0.206), vec3(0.075,0.614,0.677),smoothstep(0.42,0.579,height));
	vec3 land = mix(vec3(0.094,0.393,0.304),vec3(0.678,0.662,0.405),smoothstep(0.58,0.719,height));
	land *= 0.46 + detail*0.91;
	land = mix(land,vec3(0.94,0.91,0.86),smoothstep(0.705,0.788,height));
	vec3 albedo = mix(sea,land,smoothstep(0.570,0.577,height));
	albedo += vec3(0.14,0.24,0.17)*(1.0-smoothstep(0.001,0.008,abs(height-0.574)));
	float lat = sin(n.x*14.0)*0.062 + sin(n.x*28.0)*0.032;
	vec3 front = vec3(n.x,n.y*cos(lat)-n.z*sin(lat),n.z*cos(lat)+n.y*sin(lat));
	float cloud_bank = rock_noise(front*0.83,w);
	float storm = cloud_bank*0.65 + rock_noise(front*3.4+cloud_bank*0.13,w)*0.25 + rock_noise(front*12.0,w)*0.10;
	albedo = mix(albedo,vec3(0.84,0.951,0.974),smoothstep(0.531,0.752,storm)*0.82);
	vec3 night = vec3(0.004,0.028,0.081) + albedo*vec3(0.067,0.135,0.22);
	float ports = smoothstep(0.578,0.595,height)*smoothstep(0.68,0.814,rock_noise(front*16.7,w));
	night += vec3(1.0,0.62,0.24)*ports;
	return mix(night,albedo,lit) + vec3(0.124,0.456,0.88)*limb;
}

// Sparse impacts in 3D cells avoid longitude seams and pinching at the
// poles. Each rim and ejecta skirt ends inside the cell containing it.
vec3 crater_seed(vec3 cell) {
	vec3 v = fract(cell*vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yxz+33.33);
	return fract((v.xxy+v.yxx)*v.zyx);
}

float impact(vec3 p,vec3 sun_tangent,float rough) {
	vec3 seed = crater_seed(floor(p));
	vec3 offset = fract(p) - (vec3(0.5)+(seed-0.5)*0.45);
	float radius = 0.084 + seed.y*0.124;
	float d = length(offset)/radius;
	d *= 0.98+0.04*rough;
	float edge = 1.0-smoothstep(0.0,0.29,abs(1.0-d));
	float wall = 1.0-smoothstep(0.37,0.96,d);
	float slope = dot(sun_tangent,offset)/radius;
	return 0.32*edge + 0.63*slope*(wall-edge) - 0.31*wall
		+ 0.29*(1.0-smoothstep(0.04,0.29,d));
}

vec3 bare_rock(int id,vec3 n,vec3 w,vec3 light_dir,float lit,float limb) {
	float relief = rock_noise(n*1.03,w);
	float rock = rock_noise(n*3.71+relief*0.17,w);
	float dust = rock_noise(n*17.82,w);
	float height = relief*0.54+rock*0.33+dust*0.13;
	vec3 tangent = light_dir-dot(light_dir,n)*n;
	float pits = impact(n*4.28+3.99,tangent,dust)
		+ 0.83*impact(n*11.72+0.08,tangent,rock)
		+ 0.61*impact(n*27.3+1.93,tangent,dust)
		+ 0.36*impact(n*71.2,tangent,relief);
	vec3 clay;
	if (id == 1) {
		float salt = smoothstep(0.537,0.632,height);
		float basalt = 1.0-smoothstep(0.393,0.491,height);
		clay = mix(vec3(0.289,0.250,0.247),vec3(0.774,0.683,0.567),height);
		clay = mix(clay,vec3(0.226,0.219,0.249),basalt);
		clay = mix(clay,vec3(0.925,0.882,0.772),salt);
		clay *= 0.75+0.51*dust+pits;
	} else {
		float strata = sin((height+0.19*n.x)*112.0);
		clay = mix(vec3(0.371,0.105,0.068),vec3(0.969,0.479,0.194),smoothstep(0.36,0.58,height));
		clay += vec3(0.035,0.151,0.122)*smoothstep(0.59,0.68,height);
		clay *= 0.73+0.39*dust+0.11*strata+0.39*pits;
		clay = mix(clay,vec3(0.98,0.88,0.76),smoothstep(0.906,0.974,abs(n.x)+dust*0.036));
	}
	vec3 night = vec3(0.019,0.023,0.041)+0.124*clay;
	return mix(night,clay,lit) + vec3(0.124,0.084,0.063)*limb;
}

vec3 world_colour(int id,vec3 n,vec3 light_dir,float limb) {
	vec3 w = n*n;
	w = w*w*w;
	w /= max(w.x+w.y+w.z,0.00001);
	float illumination = dot(n,light_dir);
	if (id == 3) {
		float cells = rock_noise(n*4.31,w)*0.65+rock_noise(n*16.7,w)*0.35;
		return mix(vec3(1.0,0.31,0.04),vec3(1.0,0.94,0.77),cells*1.3)*(1.0-0.26*limb);
	}
	float lit = smoothstep(-0.15,0.18,illumination)*(0.65+0.35*max(0.0,illumination));
	if (id == 0) return ocean_colour(n,w,lit,limb);
	return bare_rock(id,n,w,light_dir,lit,limb);
}
