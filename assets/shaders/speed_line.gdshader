// One speed line of the sprint (scripts/vfx/speed_lines.gd): a thin white streak,
// tapered at both ends, faded in and out by the particle colour ramp.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float opacity : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	// UV.y runs along the streak.
	float taper = sin(UV.y * PI);
	ALBEDO = vec3(1.0);
	ALPHA = COLOR.a * taper * taper * opacity;
}
