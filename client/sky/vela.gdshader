shader_type sky;

// The active COM is at the origin of a tangent frame. The camera, ocean and
// cloud shell use the same metre scale as the flight model. Solve sphere
// intersections in this frame first, then sample the planet-fixed chart.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform mat3 inertial;
uniform mat3 geographic;
uniform vec3 sun;
uniform float height_m;
uniform float radius_m;
uniform float air;
uniform float clock;
uniform float tide_m;
uniform vec2 shore;
uniform bool has_ground;
uniform int world;
uniform int companion_world;
uniform vec4 companion;
uniform vec3 companion_sun;
uniform mat3 companion_fixed;

#include "res://client/worlds/terrain.gdshaderinc"

// The centre direction is unit length. The fourth component is the
// physical radius divided by the observer-to-centre distance.
vec3 companion_colour(vec3 ray,vec3 background) {
	float r = companion.w;
	float axial = dot(ray,companion.xyz);
	if (r <= 0.0 || axial <= 0.0) return background;
	vec3 offset = ray*axial-companion.xyz;
	float square = r*r-dot(offset,offset);
	if (square <= 0.0) return background;
	vec3 normal = (offset-ray*sqrt(square))/r;
	float limb = pow(1.0-clamp(-dot(normal,ray),0.0,1.0),3.42);
	return world_colour(companion_world,companion_fixed*normal,companion_fixed*companion_sun,limb);
}

float hash(vec3 v) {
	v = fract(v * vec3(0.113,0.131,0.123));
	v += dot(v,v.zxy + 17.873);
	return fract((v.x+v.z)*v.y);
}

vec3 cosmos(vec3 ray) {
	vec3 d = inertial * ray;
	vec3 cell = d * 310.0;
	vec3 seed = floor(cell);
	float rank = hash(seed);
	float spot = 1.0-smoothstep(0.02,0.28,length(fract(cell)-0.5));
	vec3 hue = mix(vec3(0.52,0.72,1.0), vec3(1.0,0.79,0.61),hash(seed.zxy));
	vec3 star = step(0.976,rank) * spot * hue * (0.32 + 0.62*hash(seed.yxz));
	float band = 1.0 - abs(dot(d,normalize(vec3(0.64,-0.75,0.29))));
	vec2 uv = vec2(dot(d,vec3(0.62,0.5,0.13)),dot(d,vec3(0.28,0.51,0.79)));
	float dust = texture(weather,uv*1.72).r * texture(weather,uv*5.7).r;
	return star + vec3(0.004,0.009,0.025) + vec3(0.13,0.13,0.26)*pow(band,10.0)*dust;
}

// Triplanar charting blends at the poles and across the date line.
// The near-zenith projection alone covers the launch archipelago.
float terrain(vec3 p,vec3 weights) {
	float y = texture(weather,p.xz).r;
	if (weights.y > 0.9998) return y;
	float x = texture(weather,p.yz).r;
	float z = texture(weather,p.xy).r;
	return dot(weights,vec3(x,y,z));
}

vec3 weights_for(vec3 p) {
	vec3 v = p*p;
	v = v*v*v;
	return v / max(0.00001,v.x+v.y+v.z);
}

float cloud(vec3 p,vec3 weights) {
	float bank = terrain(p/146000.0,weights);
	float folds = terrain(p/38500.0 + vec3(bank*0.16,0.0,0.0),weights);
	float wisps = terrain(p/9200.0,weights);
	return smoothstep(0.48,0.675,bank*0.42+folds*0.39+wisps*0.19);
}

vec3 coast(vec2 p,vec3 ray) {
	vec2 wind = vec2(0.41,-0.23)*clock;
	float swell = texture(weather,(p + wind) * vec2(0.0034,0.0084)).r;
	float chop = texture(weather,(p - wind * 1.6) * vec2(0.019,0.036)).r;
	float fleck = texture(weather,(p + wind * 0.31) * 0.12).r;
	float ripple = texture(weather,p * vec2(0.31,0.62) + wind * 0.12).r;
	vec2 slope = vec2(swell + 0.37 * chop - 0.685,chop + 0.36 * fleck - 0.68);
	slope += vec2(ripple - 0.5,fleck - 0.5) * 0.34;
	vec3 n = normalize(vec3(slope.x * 0.68,1.0,slope.y * 0.67));
	float silver = max(dot(reflect(ray,n),sun),0.0);
	float edge = pow(1.0-max(0.0,dot(-ray,n)),3.6);
	float reef = texture(weather,p * 0.00032).r;
	vec3 sea = mix(vec3(0.012,0.175,0.364),vec3(0.015,0.703,0.674),
		smoothstep(0.23,0.9,reef) * 0.84);
	sea += vec3(0.032,0.125,0.17) * (swell + chop - 1.0);
	sea = mix(sea, vec3(0.46,0.724,0.851),edge * 0.9);
	sea += vec3(1.0,0.98,0.76) * (1.32 * pow(silver,164.0) + 0.16 * pow(silver,17.0));
	float foam = smoothstep(0.72,0.835,(swell+chop+fleck)*0.3333);
	return mix(sea,vec3(0.94,1.0,0.985),foam);
}

vec3 surface(vec3 ray,float distance_m,vec3 normal,float orbital) {
	vec3 p = geographic * (normal * radius_m);
	vec3 weights = weights_for(p / radius_m);
	float geology = terrain(p/1130000.0,weights);
	float folds = terrain(p/330000.0+geology*0.22,weights);
	float detail = terrain(p/84000.0,weights);
	float relief = 0.66*geology + 0.22*folds + 0.12*detail;
	// Keep the launch archipelago clear of the large continental shelf.
	float launch = length((geographic * normal - vec3(0.0,1.0,0.0))*radius_m);
	relief -= (1.0-smoothstep(15000.0,82000.0,launch))*0.5;
	vec3 deep = vec3(0.018,0.108,0.216) + vec3(0.038,0.154,0.195)*detail;
	vec3 water = mix(deep,vec3(0.13,0.62,0.68),smoothstep(0.537,0.598,relief));
	vec3 land = mix(vec3(0.11,0.30,0.24),vec3(0.72,0.59,0.38),smoothstep(0.58,0.72,relief));
	land *= 0.55 + 0.82*folds;
	land = mix(land,vec3(0.89,0.90,0.94),smoothstep(0.708,0.759,relief));
	vec3 body = mix(water,land,smoothstep(0.570,0.577,relief));
	float glint = max(0.0,dot(reflect(ray,normal),sun));
	body += vec3(1.0,0.84,0.60) * (1.0 - smoothstep(0.57,0.59,relief)) * pow(glint,43.0) * 0.57;
	float nearby = 1.0 - smoothstep(4500.0,28000.0,distance_m);
	if (nearby > 0.0) {
		body = mix(body,coast(shore + (geographic * ray).xz * distance_m,ray),nearby);
	}
	float daylight = smoothstep(-0.15,0.34,dot(normal,sun));
	float scatter = 1.0-exp(-distance_m*mix(0.000081,0.0000028,orbital));
	body = mix(body,vec3(0.714,0.884,0.979),scatter * (1.0 - 0.83*orbital) * air);
	float limb = pow(1.0-max(0.0,dot(-ray,normal)),3.9);
	body = mix(body,vec3(0.28,0.69,1.0),air * limb * orbital * 0.93);
	vec3 night = vec3(0.010,0.018,0.051) + body*vec3(0.078,0.118,0.20);
	if (daylight < 1.0 && relief >= 0.574 && orbital > 0.0) {
		float network = terrain(p/43100.0,weights);
		float ports = smoothstep(0.59,0.74,network) * smoothstep(0.55,0.67,detail);
		float points = hash(floor(p/770.0));
		night += vec3(1.0,0.65,0.28)*ports*points*points*orbital;
	}
	return mix(night,body,daylight);
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	float h = max(0.005,height_m + tide_m);
	float radial = radius_m+h;
	float bottom = h*(2.0*radius_m+h);
	float along = ray.y * radial;
	float disc = along*along-bottom;
	bool ground = has_ground && along < 0.0 && disc > 0.0;
	float orbital = smoothstep(5000.0,72000.0,h);
	float distance_m = ground ? bottom/max(0.0001,sqrt(max(0.0,disc))-along) : 1e15;
	vec3 origin = vec3(0.0,radial,0.0);
	float day = smoothstep(-0.17,0.25,sun.y);
	float glow = max(dot(ray,sun),0.0);
	vec3 tint = vec3(1.0,0.82,0.61);
	vec3 color;
	if (ground) {
		vec3 normal = normalize(origin + distance_m*ray);
		if (world == 0) {
			color = surface(ray,distance_m,normal,orbital);
		} else {
			float limb = pow(1.0-clamp(-dot(normal,ray),0.0,1.0),3.42);
			color = world_colour(world,geographic*normal,geographic*sun,limb);
		}
	} else {
		float blue = max(ray.y + sqrt(bottom)/radial,0.0);
		vec3 dusk = mix(vec3(0.023,0.028,0.096),vec3(0.97,0.32,0.12),pow(glow,12.0));
		vec3 azure = mix(vec3(0.674,0.873,0.969),vec3(0.047,0.287,0.604),1.0-exp(-blue*4.55));
		azure += vec3(0.15,0.112,0.069) * pow(glow,9.0);
		vec3 space = cosmos(ray);
		space += tint * (0.38*pow(glow,340.0) + 1.5*smoothstep(0.99988,0.99996,glow));
		space = companion_colour(ray,space);
		float thick = air*(1.0-smoothstep(0.0,65000.0,h));
		float edge = max(0.0,sqrt(max(0.0,radial*radial-min(0.0,along)*min(0.0,along))) - radius_m);
		float halo = exp(-edge*0.000081)*orbital*air;
		color = mix(space,mix(dusk,azure,day),thick);
		float limb_light = smoothstep(-0.18,0.15,dot(normalize(origin-ray*min(0.0,along)),sun));
		color += halo * mix(vec3(0.047,0.122,0.31),vec3(0.075,0.39,0.89),limb_light);
		color += pow(halo,4.0) * vec3(0.47,0.64,0.78) * limb_light;
		color += thick*tint*(0.38*pow(glow,340.0) + 1.5*smoothstep(0.99988,0.99996,glow));
	}
	// The camera may be on either side of the cloud tops.
	float ceiling = 4600.0;
	float cloud_c = (h-ceiling)*(2.0*radius_m+h+ceiling);
	float cloud_disc = along*along-cloud_c;
	if (air > 0.0 && cloud_disc > 0.0) {
		float at = h < ceiling ? sqrt(cloud_disc) - along : -sqrt(cloud_disc) - along;
		if (at > 0.0 && at < distance_m) {
			vec3 hit = origin + at*ray;
			vec3 p = geographic * hit + vec3(7.5,0.0,-2.5)*clock;
			vec3 weights = weights_for(geographic * normalize(hit));
			float cover = cloud(p,weights);
			float lighting = smoothstep(-0.15,0.25,dot(normalize(hit),sun));
			float side = terrain(p/48000.0,weights);
			float horizon = 1.0-smoothstep(9000.0,92000.0,at)*(1.0-orbital);
			vec3 cloud_color = mix(vec3(0.53,0.708,0.811),vec3(1.04,1.018,0.98),
				smoothstep(0.19,0.70,side+0.18*cover-0.07*orbital));
			cloud_color *= vec3(0.107,0.124,0.17) + 0.86*lighting;
			color = mix(color,cloud_color,cover * air * horizon * smoothstep(0.0,350.0,at) * 0.91);
		}
	}
	COLOR = color;
}
