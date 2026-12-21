shader_type spatial;

// Ground of the levels: realistic grass, in three quality tiers
// (global terrain_quality: 0 low, 1 medium, 2 high).
//  low    one grass colour texture.
//  medium grass with colour, normal and roughness, repetition broken up (every
//         texture is read twice, at two scales and orientations, and blended
//         by a low-frequency noise); packed earth around the plaza.
//  high   medium, plus patches of moss and leaf litter, a second normal detail
//         and colour variation over the whole ground.
// The textures are in world space, so any mesh can use the shader.

global uniform int terrain_quality;

uniform sampler2D grass_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_noise : filter_linear_mipmap, repeat_enable;

// Tiles per metre.
uniform float grass_scale = 0.4;
uniform float litter_scale = 0.3;
uniform float dirt_scale = 0.35;
uniform vec3 dirt_tint : source_color = vec3(0.4, 0.37, 0.31);
// Packed earth around this point (xz), up to radius metres; 0 for none.
uniform vec2 earth_center = vec2(0.0);
uniform float earth_radius = 0.0;
uniform float earth_soft = 5.0;
// Overall brightness of the ground (the forest is dim).
uniform float brightness = 0.9;

varying vec3 world_position;

vec2 rotate(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float broad = texture(mask_noise, p * 0.011).r;
	float fine = texture(mask_noise, p * 0.05 + 0.37).r;
	vec3 color;
	vec3 normal = vec3(0.5, 0.5, 1.0);
	float rough = 0.95;

	if (terrain_quality == 0) {
		color = texture(grass_color, p * grass_scale).rgb;
	} else {
		// Two reads of the same texture, the second turned and at another scale.
		float mix_a = smoothstep(0.35, 0.65, broad);
		vec2 uv_a = p * grass_scale;
		vec2 uv_b = rotate(p, 1.1) * grass_scale * 0.43 + 0.5;
		color = mix(texture(grass_color, uv_a).rgb, texture(grass_color, uv_b).rgb, mix_a);
		normal = mix(texture(grass_normal, uv_a).rgb, texture(grass_normal, uv_b).rgb, mix_a);
		rough = mix(texture(grass_rough, uv_a).r, texture(grass_rough, uv_b).r, mix_a);

		if (terrain_quality >= 2) {
			// Moss and litter patches, and a finer normal detail.
			float litter_mask = smoothstep(0.52, 0.72, broad * 0.7 + fine * 0.5);
			vec2 uv_l = p * litter_scale;
			color = mix(color, texture(litter_color, uv_l).rgb * 0.95, litter_mask);
			normal = mix(normal, texture(litter_normal, uv_l).rgb, litter_mask);
			vec3 detail = texture(grass_normal, p * grass_scale * 3.1).rgb;
			normal = normalize(normal * 2.0 - 1.0 + (detail * 2.0 - 1.0) * vec3(0.5, 0.5, 0.0)) * 0.5 + 0.5;
			color *= 0.85 + 0.3 * fine;
		}

		if (earth_radius > 0.0) {
			// Ragged edge: the noise moves the border of the packed earth.
			float d = length(p - earth_center) + (fine - 0.5) * earth_soft * 1.5;
			float earth = 1.0 - smoothstep(earth_radius, earth_radius + earth_soft, d);
			vec2 uv_d = p * dirt_scale;
			color = mix(color, texture(dirt_color, uv_d).rgb * dirt_tint * 1.9, earth);
			normal = mix(normal, texture(dirt_normal, uv_d).rgb, earth);
			rough = mix(rough, 1.0, earth);
		}
	}
	ALBEDO = color * brightness;
	ROUGHNESS = rough;
	SPECULAR = 0.08;
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = 1.0;
}
