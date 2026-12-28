shader_type canvas_item;

uniform vec2 sprite_extent_px = vec2(256.0, 128.0);
uniform float feather_px : hint_range(6.0, 12.0) = 8.0;
uniform vec4 hull_rect = vec4(0.0);
uniform bool clip_interior = true;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 edge = min(UV, vec2(1.0) - UV) * sprite_extent_px;
	float feather = smoothstep(0.0, feather_px, min(edge.x, edge.y));
	float waterline = smoothstep(0.0, feather_px, (1.0 - UV.y) * sprite_extent_px.y);
	float outside = max(max(hull_rect.x - world_position.x, world_position.x - hull_rect.z),
		max(hull_rect.y - world_position.y, world_position.y - hull_rect.w));
	float cabin_mask = clip_interior ? smoothstep(0.0, feather_px, outside) : 1.0;
	COLOR.a *= feather * waterline * cabin_mask * opacity;
}
