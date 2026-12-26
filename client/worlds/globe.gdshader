shader_type spatial;
render_mode unshaded;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec3 sun;
uniform mat3 to_fixed;
uniform int world;
varying vec3 location;

void vertex() {
	location = VERTEX;
}

#include "res://client/worlds/terrain.gdshaderinc"

float line(float u) {
	float step_px = max(0.00001,fwidth(u));
	float dist = abs(fract(u-0.5)-0.5)/step_px;
	return (1.0-smoothstep(0.04,0.83,dist))*(1.0-smoothstep(0.045,0.14,step_px));
}

void fragment() {
	vec3 radial = normalize(location);
	vec3 n = to_fixed*radial;
	float illum = dot(radial,sun);
	float limb = pow(1.0-clamp(NORMAL.z,0.0,1.0),3.42);
	vec3 color = world_colour(world,n,to_fixed*sun,limb);
	if (world != 3) {
		float latitude = asin(clamp(-n.x,-1.0,1.0));
		float longitude = atan(-n.z,n.y);
		float grid = max(line(latitude/0.523598776),line(longitude/0.523598776));
		color += vec3(0.129,0.273,0.368)*grid*0.63;
		color += vec3(0.239,0.621,0.692)*line(latitude/3.14159265)*0.53;
		color += vec3(0.22,0.125,0.084)*(1.0-smoothstep(0.0,0.067,abs(illum)));
	}
	ALBEDO = color;
}
