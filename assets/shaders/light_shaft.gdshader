// Beam of light falling from above onto a hero in the start menu
// (scripts/ui/main_menu.gd): drawn additively on an open cone, brighter at the
// top, soft at its edges, fading out just above the floor.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.72, 1.0);
// 0: off, 1: full beam.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float strength = 0.22;
// Half the cone height (metres): the mesh is centred on its origin.
uniform float half_height = 2.0;

varying float height;

void vertex() {
	height = clamp(VERTEX.y / (2.0 * half_height) + 0.5, 0.0, 1.0);
}

void fragment() {
	// Faces seen edge-on are the cone's silhouette: fade them.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = facing * facing;
	float along = mix(0.3, 1.0, height) * smoothstep(0.0, 0.18, height);
	// Slow drifting streaks in the air.
	float streak = 0.85 + 0.15 * sin(UV.x * 40.0 + TIME * 0.6) * sin(UV.x * 17.0 - TIME * 0.4);
	ALBEDO = tint.rgb * intensity * strength * soft * along * streak;
}
