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

float layer(vec3 p, vec3 w) {
	return dot(w,vec3(texture(weather,p.yz).r,texture(weather,p.xz).r,texture(weather,p.xy).r));
}

float line(float coordinate) {
	float step_px = max(fwidth(coordinate),0.00001);
	float d = abs(fract(coordinate-0.5)-0.5)/step_px;
	return (1.0-smoothstep(0.05,0.91,d))*(1.0-smoothstep(0.055,0.14,step_px));
}

vec3 vela_chart(vec3 n) {
	vec3 p = n*radius_m;
	vec3 w = pow(abs(n),vec3(6.0));
	w /= w.x+w.y+w.z;
	float volcanic = layer(p/1130000.0,w);
	float ridge = layer(p/330000.0+volcanic*0.22,w);
	float flow = layer(p/84000.0,w);
	float relief = 0.66*volcanic + 0.22*ridge + 0.12*flow;
	float launch = length((n - vec3(0.0,1.0,0.0))*radius_m);
	relief -= (1.0-smoothstep(15000.0,82000.0,launch))*0.5;
	float coast = smoothstep(0.570,0.577,relief);
	float shelf = smoothstep(0.45,0.58,relief);
	float shore = 1.0-smoothstep(0.001,0.016,abs(relief-0.574));
	vec3 depth = mix(vec3(0.012,0.102,0.202),vec3(0.048,0.36,0.47),shelf);
	vec3 land = mix(vec3(0.054,0.35,0.31),vec3(0.51,0.66,0.39),smoothstep(0.55,0.74,relief));
	land *= 0.41 + 0.86*flow;
	vec3 sea = mix(depth,land,coast) + vec3(0.095,0.159,0.143)*shore;
	sea += vec3(0.047,0.094,0.128)*line(relief*16.0)*coast;
	float light = dot(n,sun);
	float daylight = smoothstep(-0.15,0.15,light);
	vec3 night = vec3(0.012,0.04,0.089) + sea*vec3(0.20,0.27,0.42);
	vec2 ports = vec2(p.x+p.y,p.z-p.y)/770.0;
	float lights = (1.0-smoothstep(0.02,0.42,length(fract(ports)-0.5)));
	night += vec3(0.91,0.64,0.4)*coast*step(0.97,hash(floor(ports)))*lights*flow;
	return mix(night,sea,daylight);
}

vec3 atlas(vec3 n,vec2 ll) {
	vec3 color = world == 0 ? vela_chart(n) : world_colour(world,n,sun,0.0);
	if (world == 3) return color;
	float light = dot(n,sun);
	float step_ll = 0.5235987756;
	float grid = max(line(ll.x/step_ll),line(ll.y/step_ll));
	grid += max(line(ll.x*6.0/step_ll),line(ll.y*6.0/step_ll))*0.31;
	float equator = 1.0-smoothstep(0.0,1.3,abs(ll.y)/max(1e-8,fwidth(ll.y)));
	color += vec3(0.24,0.60,0.78)*(grid*0.29+equator*0.26);
	color += vec3(0.23,0.17,0.09)*(1.0-smoothstep(0.0,0.078,abs(light)));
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
	space += vec3(0.49,0.75,0.92)*stars(p/14.0)*(0.55+0.38*swirl);
	float grid = max(line((p.x-640.0)/56.0),line((p.y-275.5)/56.0));
	space += vec3(0.018,0.035,0.062)*grid;
	vec3 color = space;
	if (tracking) {
		if (abs(q.x-centre_lon)<=3.141593 && abs(q.y)<=1.570797) {
			vec3 n = vec3(-sin(q.y),cos(q.y)*cos(q.x),-cos(q.y)*sin(q.x));
			color = atlas(n,q);
			float edge = min(3.141593-abs(q.x-centre_lon),1.570797-abs(q.y))*pixels;
			color += vec3(0.12,0.33,0.42)*(1.0-smoothstep(0.0,1.4,edge));
		}
	} else {
		if (d<1.0) {
			vec3 n = to_fixed * vec3(q,sqrt(max(0.0,1.0-d*d)));
			vec2 ll = vec2(atan(-n.z,n.y),asin(clamp(-n.x,-1.0,1.0)));
			vec3 planet = atlas(n,ll);
			if (atmosphere) planet += vec3(0.06,0.21,0.32)*pow(d,6.0);
			color = mix(space,planet,solid ? 1.0 : 0.44);
		}
		if (atmosphere && px>0.0) {
			float air_px = pixels*air_height_m/radius_m;
			float line_px = abs(px-air_px);
			color += vec3(0.039,0.213,0.335)*(1.0-smoothstep(0.0,air_px,px));
			color += vec3(0.06,0.23,0.33)*(1.0-smoothstep(0.0,1.3,line_px));
		}
		vec3 rim = vec3(0.10,0.56,0.83)*exp(-abs(px)*0.27);
		color += rim + vec3(0.31,0.43,0.49)*(1.0-smoothstep(0.35,1.35,abs(px)));
	}
	float mask = 1.0-smoothstep(-0.1,3.0,max(area.x,area.y));
	COLOR = vec4(mix(space*0.77,color,mask),1.0);
}
