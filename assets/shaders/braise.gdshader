shader_type spatial;
render_mode unshaded, cull_disabled;

// Embers and flames of the village kit: unlit, colours from the vertex colors,
// the flames sway with the wind weight (alpha of the vertex colors).

uniform float wind_strength = 0.05;
uniform float wind_speed = 3.0;

void vertex() {
	float w = COLOR.a;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wind_speed;
	VERTEX.x += sin(t + wp.x * 2.0 + wp.z) * wind_strength * w;
	VERTEX.z += cos(t * 0.8 + wp.z * 2.0) * wind_strength * w;
}

void fragment() {
	float near_alpha = smoothstep(0.9, 2.7, length(VERTEX));
	if (near_alpha < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	ALBEDO = COLOR.rgb;
}
