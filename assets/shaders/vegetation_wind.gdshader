shader_type spatial;
render_mode cull_disabled;

// Decor kit material: colour from the vertex colors, wind from their alpha
// (0 at the base, 1 at the tips). Shared by bark, foliage and cloth.

global uniform vec3 player_position;

const float CAMERA_FADE_START = 0.9;
const float CAMERA_FADE_END = 2.7;

uniform float wind_strength = 0.08;
uniform float wind_speed = 1.2;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
// Light passing through thin surfaces (leaves, cloth).
uniform vec3 backlight : source_color = vec3(0.0);

void vertex() {
	float w = COLOR.a;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wind_speed;
	VERTEX.x += sin(t + wp.x * 0.6 + wp.z * 0.4) * wind_strength * w;
	VERTEX.z += cos(t * 0.8 + wp.z * 0.5) * wind_strength * w;
}

void fragment() {
	// Anything between the camera and the hero dissolves (dither) instead of blocking the view.
	float near_alpha = smoothstep(CAMERA_FADE_START, CAMERA_FADE_END, length(VERTEX));
	// Cut a tunnel along the line of sight from the camera to the hero.
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 from_camera = world_pos - CAMERA_POSITION_WORLD;
	vec3 sight = player_position + vec3(0.0, 1.1, 0.0) - CAMERA_POSITION_WORLD;
	float sight_length = max(length(sight), 0.01);
	float along = dot(from_camera, sight) / sight_length;
	float off_axis = length(from_camera - sight * (along / sight_length));
	float tunnel = (1.0 - smoothstep(0.9, 1.7, off_axis)) * (1.0 - smoothstep(sight_length - 1.2, sight_length - 0.4, along));
	near_alpha = min(near_alpha, 1.0 - tunnel);
	if (near_alpha < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	BACKLIGHT = backlight;
}
