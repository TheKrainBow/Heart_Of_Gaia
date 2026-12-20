// Speed streaks around a hero spinning on itself (scripts/vfx/spin_streaks.gd):
// thin white arcs drawn on an open cylinder, each with a bright head and a tail
// fading behind it. The cylinder turns with the hero (counterclockwise seen from
// above), so the tails trail behind the turn. progress goes 0 -> 1 over the spin.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.45;
uniform float seed = 0.0;
uniform int streak_count = 3;
// Half the cylinder height (metres): the streaks spread over it.
uniform float half_height = 0.75;
// Length of a tail, radians around the hero.
uniform float tail = 2.4;
// Line thickness at the head (metres).
uniform float thickness = 0.01;
// The heads run ahead of the turn by this many radians over the spin.
uniform float lead = 3.0;

varying vec3 local_pos;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// Grows counterclockwise seen from above, like a turn around +Y.
	float angle = atan(-local_pos.z, local_pos.x);
	float alpha = 0.0;
	for (int i = 0; i < streak_count; i++) {
		float n = float(i) + seed * 17.0;
		float slot = (float(i) + 0.5) / float(streak_count) + (hash(n) - 0.5) * 0.25;
		float head = hash(n + 3.7) * TAU + progress * lead;
		float behind = mod(head - angle, TAU);
		float trail = 1.0 - behind / tail;
		if (trail <= 0.0) {
			continue;
		}
		// Tails dip a little: the hero rises while turning.
		float height = mix(-half_height, half_height, slot) - behind * 0.05;
		float w = thickness * (0.3 + 0.7 * trail);
		float d = abs(local_pos.y - height);
		float line = 1.0 - smoothstep(w, w + fwidth(local_pos.y) * 1.5, d);
		alpha = max(alpha, line * trail * trail);
	}
	float fade = smoothstep(0.0, 0.15, progress) * (1.0 - smoothstep(0.55, 1.0, progress));
	ALBEDO = vec3(1.0);
	ALPHA = alpha * fade * opacity;
}
