shader_type spatial;
// The glowing grid far below the courses. It fades out with distance.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 tint = vec3(0.55, 0.08, 0.95);
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = world_pos.xz / 6.0;
	vec2 w = fwidth(g);
	vec2 d = abs(fract(g - 0.5) - 0.5);
	vec2 l = (1.0 - smoothstep(vec2(0.012), vec2(0.012) + w * 1.5, d)) * clamp(0.06 / max(w, vec2(0.0001)), 0.0, 1.0);
	float fade = exp(-length(world_pos.xz - CAMERA_POSITION_WORLD.xz) / 55.0);
	ALBEDO = tint * max(l.x, l.y) * fade;
}
