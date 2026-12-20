// Air ring under the hero's feet at the air jump (scripts/vfx/air_ring.gd): a thin
// white circle that widens a little and fades. progress goes 0 -> 1 over its life.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
// Circle radius at the start and at the end, as a fraction of the quad's half size.
uniform float start_radius = 0.55;
uniform float end_radius = 0.95;
// Line width, as a fraction of the quad's half size.
uniform float width = 0.025;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float grow = 1.0 - pow(1.0 - progress, 2.0);
	float d = abs(r - mix(start_radius, end_radius, grow));
	// Anti-aliased line, thinning as it fades.
	float w = width * (1.0 - 0.5 * progress);
	float line = 1.0 - smoothstep(w, w + fwidth(r) * 1.5, d);
	ALBEDO = tint.rgb;
	ALPHA = line * opacity * (1.0 - progress) * (1.0 - progress);
}
