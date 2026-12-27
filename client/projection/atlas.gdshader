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

#include "res://client/projection/vela_relief.gdshaderinc"

vec3 atlas(vec3 n,vec2 ll) {
	vec3 color = world == 0 ? vela_relief(n,sun,to_fixed[2],radius_m,atmosphere,tracking) : world_colour(world,n,sun,0.0);
	if (world == 3) return color;
	return survey_grid(color,ll,tracking);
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
			if (atmosphere) planet = limb_tint(planet,mu,dot(n,sun));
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
