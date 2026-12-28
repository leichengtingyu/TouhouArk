shader_type canvas_item;

uniform vec2 sprite_extent_px = vec2(256.0, 128.0);
uniform float feather_px : hint_range(6.0, 12.0) = 8.0;
uniform vec4 hull_rect = vec4(0.0);
uniform vec4 surface_wave;
uniform float travel;
uniform bool clip_interior = true;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 edge = min(UV, vec2(1.0) - UV) * sprite_extent_px;
	float feather = smoothstep(0.0, feather_px, min(edge.x, edge.y));
	// Same swell as the foreground breaker, in world coordinates.
	float x = (world_position.x + surface_wave.x) / max(surface_wave.z, 1.0);
	float a = TAU * (x - travel);
	float secondary = TAU * (0.62 * x + travel);
	float roll = a + 0.53 * sin(a) - 0.36 * cos(a) + 0.24 * sin(secondary);
	float swell = cos(roll) + 0.13 * sin(3.0 * roll) + 0.12 * sin(secondary);
	float depth = world_position.y - surface_wave.y + surface_wave.w * swell;
	float waterline = 1.0 - smoothstep(-4.0, feather_px * 2.0, depth);
	float outside = max(max(hull_rect.x - world_position.x, world_position.x - hull_rect.z),
		max(hull_rect.y - world_position.y, world_position.y - hull_rect.w));
	float cabin_mask = clip_interior ? smoothstep(0.0, feather_px, outside) : 1.0;
	COLOR.a *= feather * waterline * cabin_mask * opacity;
}
