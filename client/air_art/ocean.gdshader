shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float wake_speed;
uniform vec3 craft;
uniform vec3 sun;
uniform vec2 stern;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec3 ray = CAMERA_POSITION_WORLD - world;
	float dist = length(ray);
	vec3 view = ray / dist;
	vec2 motion = vec2(0.41,-0.23)*clock;
	float swell = texture(weather,(p + motion) * vec2(0.0034,0.0084)).r;
	float chop = texture(weather,(p - motion * 1.6) * vec2(0.019,0.036)).r;
	float fleck = texture(weather,(p + motion * 0.31) * 0.12).r;
	float ripple = texture(weather,p * vec2(0.31,0.62) + motion * 0.12).r;
	vec2 slope = vec2(swell + 0.37 * chop - 0.685,chop + 0.36 * fleck - 0.68);
	slope += vec2(ripple - 0.5,fleck - 0.5) * 0.34;
	vec3 normal = normalize(vec3(slope.x * 0.68,1.0,slope.y * 0.67));
	float shimmer = pow(max(dot(reflect(-view,normal),sun),0.0),164.0);
	float silver = pow(max(dot(reflect(-view,normal),sun),0.0),17.0);
	float grazing = pow(1.0-max(0.0,dot(view,normal)),3.6);
	float reef = texture(weather,p * 0.00032).r;
	vec3 sea = mix(vec3(0.012,0.176,0.352),vec3(0.015,0.711,0.691),
		smoothstep(0.27,0.9,reef) * 0.84);
	sea += vec3(0.032,0.125,0.17) * (swell + chop - 1.0);
	sea = mix(sea, vec3(0.46,0.724,0.851),grazing * 0.87);
	sea += vec3(1.0,0.98,0.76) * (1.32 * shimmer + 0.135 * silver);
	float foam = smoothstep(0.73,0.856,(swell+chop+fleck)*0.3333);
	// A local wake starts under the two hulls when the contact model reports water.
	vec2 delta = p - craft.xz;
	float aft = dot(delta,stern);
	float beam = abs(dot(delta,vec2(-stern.y,stern.x)));
	float length_m = wake_speed*1.9 + 1.0;
	float hull = abs(beam - 1.5 - max(aft,0.0)*0.24 + (swell-0.5)*1.12 + (fleck-0.5)*0.5);
	float spray = 1.0 - smoothstep(0.12,1.1 + max(aft,0.0)*0.13,hull);
	spray *= smoothstep(-3.3,0.36,aft) * (1.0-smoothstep(0.0,length_m,aft));
	spray += 0.29 * smoothstep(0.0,2.7,aft) * (1.0-smoothstep(2.0,12.0,beam));
	foam += spray * smoothstep(0.0,11.0,wake_speed) * (0.12+0.46*chop+0.48*fleck+0.62*ripple) * (1.0-smoothstep(0.0,length_m,aft));
	sea = mix(sea,vec3(0.93,1.0,0.985),min(1.0,foam));
	vec2 shade = delta + sun.xz * craft.y / sun.y;
	float chord = dot(shade,stern);
	float span = dot(shade,vec2(-stern.y,stern.x));
	float outline = min(length(vec2(chord/1.26,span/7.8)),length(vec2((chord-0.75)/4.91,span/0.98)));
	sea *= 1.0 - (1.0-smoothstep(0.86,1.3,outline))*0.49*exp(-0.02*abs(craft.y));
	ALBEDO = mix(sea,vec3(0.82,0.924,0.955),1.0-exp(-0.000255*dist));
}
