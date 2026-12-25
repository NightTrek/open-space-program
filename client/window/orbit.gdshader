shader_type sky;

// Analytic spheres in eye-relative coordinates. xyz is a unit vector to
// the centre, w is physical radius / centre distance, independent of zoom.
uniform vec4 sphere[4];
uniform vec4 sunlight[4];
uniform vec4 occluder[4];
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D scars : filter_linear_mipmap, repeat_enable;
uniform vec3 forward;
uniform float lens;
uniform float clock;
uniform float star_detail;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031,0.103,0.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

vec3 sparkles(vec3 ray, float cells, float hit) {
	vec3 u = ray * cells;
	vec3 cell = floor(u);
	float key = hash(cell);
	vec3 result = vec3(0.0);
	if (key < hit) {
		vec3 delta = fract(u)-0.5;
		float dist = length(delta);
		float power = 1.0-key/hit;
		float core = 1.0-smoothstep(0.0,0.071+power*0.154,dist);
		vec3 tint = mix(vec3(0.52,0.762,1.0),vec3(1.0,0.79,0.55),hash(cell+21.4));
		result = tint*(core*1.72 + 0.135*(1.0-smoothstep(0.0,0.45,dist))*power);
	}
	return result;
}

vec3 deep_space(vec3 ray) {
	float h = dot(ray,normalize(vec3(0.46,0.76,0.213)));
	vec2 u = ray.xy*0.42+ray.z*vec2(0.24,-0.36);
	float billow = texture(grain,u).r;
	float dust = texture(grain,u*4.52).r;
	float grains = texture(grain,u*19.1).r;
	float cloud = exp(-8.0*abs(h+0.12*(billow-0.5))) * (0.25+billow+dust*0.37);
	vec3 sky = vec3(0.007,0.017,0.045);
	sky += mix(vec3(0.019,0.092,0.139),vec3(0.146,0.075,0.174),billow) * (0.38+dust*0.97) * cloud;
	sky += vec3(0.44,0.58,0.81) * cloud * smoothstep(0.57,0.91,grains) * 0.36;
	vec3 pinpoints = sparkles(ray,211.0,0.062) + sparkles(ray,394.0,0.18)*0.45;
	return sky + pinpoints*star_detail;
}

vec3 weights(vec3 p) {
	vec3 w = p*p;
	w *= w;
	return w / max(0.00001,w.x+w.y+w.z);
}

float relief(vec3 n, float scale) {
	vec3 w = weights(n);
	return dot(w,vec3(texture(grain,n.yz*scale).r,texture(grain,n.zx*scale).r,texture(grain,n.xy*scale).r));
}

float eclipse(vec3 normal, vec3 lamp, vec4 moon) {
	vec3 aim = moon.xyz-normal;
	float along = dot(aim,lamp);
	float offset = length(aim-lamp*along);
	float penumbra = max(0.001,along*0.012);
	return along < 0.0 || moon.w == 0.0 ? 1.0 : smoothstep(moon.w-penumbra,moon.w+penumbra,offset);
}

vec3 sea_world(vec3 n, vec3 ray, vec3 lamp, float lit, float rim) {
	float shelf = relief(n,0.83)*0.65 + relief(n,3.8)*0.25 + relief(n,18.3)*0.1;
	float shoal = smoothstep(0.53,0.659,shelf);
	vec3 water = mix(vec3(0.01,0.058,0.169),vec3(0.025,0.346,0.69),shelf);
	water = mix(water,vec3(0.037,0.731,0.718),shoal);
	float glint = pow(max(0.0,dot(reflect(ray,n),lamp)),110.0);
	water += vec3(1.0,0.883,0.581)*glint*0.83;
	vec3 moss = mix(vec3(0.85,0.741,0.415),vec3(0.128,0.434,0.242),smoothstep(0.657,0.73,shelf));
	vec3 ground = mix(water,moss,smoothstep(0.646,0.666,shelf));
	ground = mix(ground,vec3(0.84,0.947,1.0),smoothstep(0.877,1.011,abs(n.y)+shelf*0.093));
	// Shear the weather field with latitude and advect only its cloud layer.
	float angle = 0.035*sin(15.0*n.y) + 0.018*sin(28.0*n.y) + clock;
	vec3 swirl = vec3(cos(angle)*n.x+sin(angle)*n.z,n.y,-sin(angle)*n.x+cos(angle)*n.z);
	float sky = relief(swirl,1.42)*0.62+relief(swirl,6.3)*0.23+relief(swirl,24.0)*0.15;
	float cloud = smoothstep(0.481,0.646,sky);
	ground *= 1.0-0.19*smoothstep(0.485,0.57,sky);
	ground = mix(ground,vec3(0.906,0.949,0.993),cloud);
	ground = ground * lit + vec3(0.008,0.019,0.046);
	return mix(ground,vec3(0.29,0.704,1.0),rim*(0.12+0.74*lit));
}

float crater(vec3 n) {
	vec3 w = weights(n);
	return dot(w,vec3(texture(scars,n.yz*0.64).r,texture(scars,n.zx*0.64).r,texture(scars,n.xy*0.64).r));
}

vec3 salt_world(vec3 n, vec3 lamp, float lit, float rim) {
	float band = relief(n,1.35);
	float vein = relief(n,5.1);
	float grit = relief(n,24.0);
	float craters = crater(n);
	float ridges = 1.0-smoothstep(0.013,0.065,abs(0.486-band*0.67-vein*0.33));
	float salt = smoothstep(0.582,0.683,0.55*band+0.29*vein+0.16*grit);
	vec3 clay = mix(vec3(0.327,0.189,0.149),vec3(0.85,0.636,0.439),band);
	clay = mix(clay,vec3(0.258,0.143,0.14),ridges*0.87);
	clay = mix(clay,vec3(1.0,0.97,0.836),salt);
	float wall = craters-crater(normalize(n+lamp*0.0043));
	float shadow = 1.0+clamp(2.9*wall,-0.68,0.74)+0.75*(craters-0.5);
	float stone = 0.78+0.41*grit+0.51*(vein-0.5);
	return clay*stone*shadow*(0.139+lit) + vec3(0.03,0.041,0.068)*rim;
}

vec3 dry_world(vec3 n, float lit, float rim) {
	float band = relief(n,0.783);
	float streak = relief(n,4.87);
	float sand = relief(n,22.0);
	float height = band*0.62+streak*0.29+sand*0.09;
	float steppe = smoothstep(0.426,0.54,height);
	float high = smoothstep(0.576,0.595,height);
	vec3 ground = mix(vec3(0.259,0.087,0.104),vec3(0.919,0.336,0.116),steppe);
	ground = mix(ground,vec3(0.997,0.658,0.336),high);
	ground *= 0.906 + (sand-0.46)*0.35 + sin(height*212.0)*0.072;
	float ice = smoothstep(0.942,0.988,abs(n.y)+(streak-0.5)*0.22);
	ground = mix(ground,vec3(0.953,0.868,0.762),ice);
	float haze = relief(vec3(n.x,n.y*3.1,n.z+sin(clock)*0.08),2.52);
	ground = mix(ground,vec3(0.972,0.673,0.371),smoothstep(0.614,0.815,haze)*0.52);
	return ground*(lit+0.084) + vec3(1.0,0.54,0.286)*rim*(0.117+0.51*lit);
}

vec3 photosphere(vec3 n, float edge) {
	vec3 drift = vec3(cos(clock),sin(clock),0.0);
	float cells = relief(n+drift*0.125,8.0);
	float threads = relief(n+drift*0.016,63.0);
	float hot = cells*0.7 + 0.3*threads;
	float light = smoothstep(0.0,0.82,hot);
	return vec3(1.0,0.36,0.052) + vec3(0.27,0.58,0.418) * light * (1.0-0.58*edge);
}

vec3 dome(vec3 ray) {
	float nearest = 1.0e30;
	int object = -1;
	vec3 normal = vec3(0.0);
	vec3 halo = vec3(0.0);
	for (int i=0; i<4; i++) {
		vec4 body = sphere[i];
		float facing = dot(body.xyz,ray);
		if (facing <= 0.0) continue;
		vec3 rejection = cross(cross(ray,body.xyz),ray)/body.w;
		float radius = length(rejection);
		if (radius <= 1.0 && sunlight[i].w < nearest) {
			object = i;
			nearest = sunlight[i].w;
			normal = -rejection - ray*sqrt(max(0.0,1.0-radius*radius));
		}
		if (radius > 1.0 && i == 3 && radius < 34.0) {
			vec3 u = normalize(rejection);
			float flare = 0.56 + 0.89*relief(u,0.68);
			halo += vec3(1.0,0.591,0.223)*(0.91*exp(-5.4*(radius-1.0))*flare+0.21*exp(-0.49*(radius-1.0)));
			halo += vec3(1.0,0.879,0.637)*0.31*exp(-0.171*radius);
		}
		if (radius > 1.0 && radius < 1.12 && (i == 0 || i == 2)) {
			float h = (radius-1.0) * (i == 0 ? 59.0 : 117.0);
			float sun = smoothstep(-0.31,0.5,dot(-rejection,sunlight[i].xyz));
			halo += (i == 0 ? vec3(0.18,0.605,1.0) : vec3(0.995,0.58,0.34)) * exp(-h) * (0.157+sun);
		}
	}
	if (object < 0) return deep_space(ray)+halo;
	vec3 n = normalize(normal);
	vec3 lamp = sunlight[object].xyz;
	float light = dot(n,lamp);
	float direct = eclipse(n,lamp,occluder[object]);
	float day = smoothstep(-0.036,0.085,light)*sqrt(max(0.0,light+0.036))*direct;
	float rim = pow(1.0-max(0.0,dot(-ray,n)),2.83);
	if (object == 0) return sea_world(n,ray,lamp,day,rim);
	if (object == 1) return salt_world(n,lamp,day,rim);
	if (object == 2) return dry_world(n,day,rim);
	return photosphere(n,rim);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = vec3(0.0);
	} else {
		// Zooming a distant world only narrows the lens. Apparent separation,
		// direction and occultation use the same rays at every magnification.
		vec3 toward = forward * dot(EYEDIR,forward);
		vec3 ray = normalize(toward+(EYEDIR-toward)*lens);
		COLOR = dome(ray);
	}
}
