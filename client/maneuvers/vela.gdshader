shader_type spatial;
render_mode unshaded;

uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec3 sun;
uniform mat3 to_fixed;
uniform float radius_m;
uniform bool atmosphere;
varying vec3 location;

#include "res://client/worlds/terrain.gdshaderinc"
#include "res://client/projection/vela_relief.gdshaderinc"

void vertex() {
	location = VERTEX;
}

void fragment() {
	// Lens renders a unit sphere with an orthographic camera. Pan changes
	// the centre of the globe, never the direction of its ocean highlight.
	vec3 n = to_fixed * normalize(location);
	vec3 light_dir = to_fixed * sun;
	vec3 eye = to_fixed * INV_VIEW_MATRIX[2].xyz;
	vec3 color = vela_relief(n,light_dir,eye,radius_m,atmosphere,false);
	vec2 ll = vec2(atan(-n.z,n.y),asin(clamp(-n.x,-1.0,1.0)));
	color = survey_grid(color,ll,false);
	if (atmosphere) color = limb_tint(color,clamp(dot(n,eye),0.0,1.0),dot(n,light_dir));
	ALBEDO = color;
}
