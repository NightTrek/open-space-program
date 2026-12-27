shader_type canvas_item;
render_mode unshaded;

// Orthographic sphere or equirectangular ground chart. Survey grid lines
// stay locked to the planet while the observer pans and rotates the map.
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform mat3 to_fixed;
uniform vec3 sun;
uniform vec2 canvas;
uniform vec2 disk;
uniform float centre_lon;
uniform float air_height_m;
uniform float pixels;
uniform float radius_m;
uniform bool tracking;
uniform bool atmosphere;
uniform bool solid;
uniform int world;

#include "res://client/worlds/terrain.gdshaderinc"

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*vec3(0.113,0.131,0.123));
	v += dot(v,v.zxy + 17.873);
	return fract((v.x+v.z)*v.y);
}

float stars(vec2 p) {
	vec2 cell = floor(p);
	float rank = hash(cell);
	vec2 offset = vec2(hash(cell + 53.0),hash(cell+106.0));
	float d = length(fract(p)-mix(vec2(0.12),vec2(0.88),offset));
	return (1.0-smoothstep(0.0,0.121,d))*smoothstep(0.65,0.95,rank);
}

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

vec3 vela_chart(vec3 n) {
	vec3 w = n*n;
	w = w*w*w;
	w /= w.x+w.y+w.z;
	vec3 p = n*radius_m;
	// Keep the range's geological detail and the launch archipelago clearing.
	// Offset the lowland and highland samples away from the texture's fold.
	float folds = texture(weather,0.32*(n.zy + n.x*vec2(0.63,-0.42)) + vec2(0.19,0.34)).r;
	float bank = rock_noise(p/1130000.0+folds*0.29,w);
	float ridges = rock_noise(p/330000.0+bank*0.22,w);
	float detail = texture(weather,(p.zy + p.x * vec2(0.39,0.23))/84000.0).r;
	float launch = length(p-vec3(0.0,radius_m,0.0));
	float height = shelves(n) + 0.13*(bank-0.5) + 0.046*(ridges-0.5) + 0.014*(detail-0.5);
	height -= (1.0-smoothstep(15000.0,82000.0,launch))*0.5;
	float aa = clamp(fwidth(height)*0.46,0.001,0.011);
	float shore = smoothstep(-aa,aa,height);
	float shelf = smoothstep(-0.054,0.006,height);
	vec3 sea = mix(vec3(0.014,0.080,0.18),vec3(0.036,0.24,0.40),smoothstep(-0.225,-0.01,height));
	sea = mix(sea,vec3(0.055,0.43,0.52),shelf*shelf);
	float light = dot(n,sun);
	if (!tracking) {
		float shine = max(dot(reflect(-to_fixed[2],n),sun),0.0);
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
	vec2 toward_sun = sun.yz + sun.x*shear;
	float shade = texture(weather,(sky+toward_sun*0.024)*0.49+0.16).r;
	if (atmosphere) {
		float shadow = smoothstep(0.50,0.67,shade*0.65+wisps*0.35);
		surface *= 1.0 - shadow*(tracking ? 0.09 : 0.24);
		vec3 white = mix(vec3(0.47,0.64,0.78),vec3(0.90,0.94,0.98),smoothstep(-0.1,0.09,haze-shade));
		surface = mix(surface,white,cloud*(tracking ? 0.19 : 0.79));
	}
	vec3 dark = vec3(0.008,0.026,0.072) + surface*vec3(0.11,0.18,0.24);
	float ports = smoothstep(0.66,0.80,detail) * smoothstep(0.53,0.71,ridges);
	dark += vec3(0.83,0.54,0.24)*shore*ports;
	if (tracking) dark += surface*0.095;
	vec3 day = surface*(0.38+0.77*sqrt(max(0.0,light)));
	return mix(dark,day,smoothstep(-0.12,0.18,light));
}

vec3 atlas(vec3 n,vec2 ll) {
	vec3 color = world == 0 ? vela_chart(n) : world_colour(world,n,sun,0.0);
	if (world == 3) return color;
	float step_ll = 0.5235987756;
	float grid = max(line(ll.x/step_ll),line(ll.y/step_ll));
	if (tracking) {
		grid += max(line(ll.x*6.0/step_ll),line(ll.y*6.0/step_ll))*0.22;
		float equator = 1.0-smoothstep(0.0,1.3,abs(ll.y)/max(1e-8,fwidth(ll.y)));
		color += vec3(0.24,0.60,0.78)*(grid*0.29+equator*0.26);
	} else {
		color += vec3(0.16,0.26,0.34)*grid*0.13;
	}
	return color;
}

void fragment() {
	vec2 p = UV*canvas;
	vec2 q = (p-disk)*vec2(1.0,-1.0)/max(pixels,1e-8);
	float d = length(q);
	float px = (d-1.0)*pixels;
	vec2 area = abs(p-vec2(640.0,275.5))-vec2(368.0,170.5);
	float vignette = 1.0-smoothstep(240.0,640.0,length(p-vec2(640.0,303.0)));
	float swirl = texture(weather,p/1024.0).r*texture(weather,p/333.0).r;
	vec3 space = vec3(0.014,0.032,0.065) + vignette*vec3(0.009,0.020,0.042);
	space += vec3(0.029,0.067,0.111)*swirl;
	space += vec3(0.32,0.50,0.61)*stars(p/14.0)*(0.55+0.38*swirl);
	float grid = max(line((p.x-640.0)/56.0),line((p.y-275.5)/56.0));
	space += vec3(0.012,0.021,0.034)*grid;
	vec3 color = space;
	if (tracking) {
		if (abs(q.x-centre_lon)<=3.141593 && abs(q.y)<=1.570797) {
			vec3 n = vec3(-sin(q.y),cos(q.y)*cos(q.x),-cos(q.y)*sin(q.x));
			color = atlas(n,q);
			float edge = min(3.141593-abs(q.x-centre_lon),1.570797-abs(q.y))*pixels;
			color += vec3(0.12,0.33,0.42)*(1.0-smoothstep(0.0,1.4,edge));
		}
	} else {
		// Orthographic ray, looking down -Z. Soften the silhouette over
		// one display pixel, even when the plot is enlarged.
		float feather = max(0.00001,0.5*fwidth(px));
		float mu = sqrt(max(0.0,1.0-d*d));
		if (px<feather) {
			vec3 n = to_fixed * vec3(q/max(1.0,d),mu);
			vec2 ll = vec2(atan(-n.z,n.y),asin(clamp(-n.x,-1.0,1.0)));
			vec3 planet = atlas(n,ll);
			if (atmosphere) {
				float lit = smoothstep(-0.19,0.29,dot(n,sun));
				vec3 blue = mix(vec3(0.04,0.10,0.22),vec3(0.31,0.68,0.98),lit);
				planet = mix(planet,blue,pow(1.0-mu,2.6)*0.89);
			}
			float cover = 1.0-smoothstep(-feather,feather,px);
			color = mix(space,planet,cover*(solid ? 1.0 : 0.44));
		}
		if (atmosphere && px > -feather && px < pixels*air_height_m/radius_m) {
			float h = max(px,0.0)/max(0.00001,pixels*air_height_m/radius_m);
			float light = dot(to_fixed * vec3(q/max(d,0.00001),0.0),sun);
			float lit = smoothstep(-0.19,0.29,light);
			vec3 scatter = mix(vec3(0.031,0.068,0.17),vec3(0.21,0.56,0.88),lit);
			color += scatter*exp(-5.6*h)*(1.0-smoothstep(0.74,1.0,h))*smoothstep(-feather,feather,px);
		}
	}
	float mask = 1.0-smoothstep(-0.1,3.0,max(area.x,area.y));
	COLOR = vec4(mix(space*0.77,color,mask),1.0);
}
