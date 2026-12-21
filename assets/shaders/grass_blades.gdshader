shader_type spatial;
render_mode cull_disabled;

// Grass clumps around the camera. One fixed set of clumps (a MultiMesh) is
// wrapped around the camera in the vertex shader: whichever way the camera
// moves, the clumps stay put in the world and the ones leaving the patch
// reappear on the other side, so the grass is everywhere with a fixed budget.
// Instances carry no rotation: INSTANCE_CUSTOM = (yaw, scale, random, random).
// The grass sways in the wind and bends away from the player.

global uniform vec3 player_position;

// Side of the square patch (m) and the distances where the grass fades out.
uniform float patch_size = 60.0;
uniform float fade_start = 18.0;
uniform float fade_end = 28.0;
uniform vec3 base_color : source_color = vec3(0.07, 0.11, 0.04);
uniform vec3 tip_color : source_color = vec3(0.3, 0.42, 0.14);
uniform vec3 dry_color : source_color = vec3(0.34, 0.32, 0.15);
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.5;
// No grass inside this circle (xz centre, radius, soft edge): the village plaza.
uniform vec2 clear_center = vec2(0.0);
uniform float clear_radius = 0.0;
uniform float clear_soft = 5.0;
// Boxes without grass (the insides of the buildings): xz centre and the cos / sin of the
// yaw in hole_a, half sizes in hole_b.
uniform int hole_count = 0;
uniform vec4 hole_a[16];
uniform vec4 hole_b[16];

varying float height_ratio;
varying vec2 randoms;

void vertex() {
	vec2 base = MODEL_MATRIX[3].xz;
	vec2 cam = CAMERA_POSITION_WORLD.xz;
	vec2 wrapped = base + patch_size * floor((cam - base) / patch_size + 0.5);
	float dist = length(wrapped - cam);
	float keep = 1.0 - smoothstep(fade_start, fade_end, dist);
	if (clear_radius > 0.0) {
		float edge = (INSTANCE_CUSTOM.z - 0.5) * clear_soft;
		keep *= smoothstep(clear_radius, clear_radius + clear_soft, length(wrapped - clear_center) + edge);
	}
	for (int i = 0; i < hole_count; i++) {
		vec2 d = wrapped - hole_a[i].xy;
		vec2 local = vec2(hole_a[i].z * d.x - hole_a[i].w * d.y, hole_a[i].w * d.x + hole_a[i].z * d.y);
		if (abs(local.x) < hole_b[i].x && abs(local.y) < hole_b[i].y) {
			keep = 0.0;
		}
	}

	float yaw = INSTANCE_CUSTOM.x;
	float c = cos(yaw);
	float s = sin(yaw);
	vec3 v = vec3(c * VERTEX.x + s * VERTEX.z, VERTEX.y, -s * VERTEX.x + c * VERTEX.z);
	v *= INSTANCE_CUSTOM.y * keep;

	float h = UV.y;
	float sway = h * h;
	float phase = dot(wrapped, vec2(0.37, 0.53));
	float gust = sin(TIME * wind_speed + phase) + 0.5 * sin(TIME * wind_speed * 2.3 + phase * 1.7);
	vec3 world = vec3(wrapped.x, 0.0, wrapped.y) + v;
	world.x += gust * wind_strength * sway * INSTANCE_CUSTOM.y;
	world.z += cos(TIME * wind_speed * 0.8 + phase) * wind_strength * 0.6 * sway * INSTANCE_CUSTOM.y;

	// The player pushes the grass aside and flattens it a little.
	vec2 away = world.xz - player_position.xz;
	float push = (1.0 - smoothstep(0.0, 1.2, length(away))) * sway;
	world.xz += normalize(away + vec2(0.0001)) * push * 0.55;
	world.y -= push * 0.3 * h;

	VERTEX = world - MODEL_MATRIX[3].xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	height_ratio = h;
	randoms = INSTANCE_CUSTOM.zw;
}

void fragment() {
	vec3 tip = mix(tip_color, dry_color, smoothstep(0.7, 1.0, randoms.y) * 0.7);
	vec3 color = mix(base_color, tip, height_ratio) * (0.8 + 0.4 * randoms.x);
	ALBEDO = color;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = color * 0.35;
}
