// Cel-style shadow decal: darkens whatever ground is underneath by multiplying
// it with a flat shadow tint. Hard edge (no soft gradient) to match the toon look.
// round = true: an oval blob (karts, item boxes, rocks); false: a solid strip (walls).
// Fades out with distance so it doesn't fight the fog.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.62, 0.58, 0.8, 1.0);
uniform bool round = true;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

varying float dist;

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float inside = 1.0;
	if (round) {
		float d = length(UV - vec2(0.5)) * 2.0;
		inside = 1.0 - step(0.86, d);
	}
	float fade = 1.0 - smoothstep(55.0, 110.0, dist);
	float k = inside * fade * strength * COLOR.a;
	ALBEDO = mix(vec3(1.0), tint.rgb, k);
}
