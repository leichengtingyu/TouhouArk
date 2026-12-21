shader_type canvas_item;

uniform float contrast = 1.0;
uniform float night_mix = 0.0;
uniform vec3 night_ink = vec3(0.14, 0.19, 0.24);

void fragment() {
	vec3 base = mix(vec3(0.55, 0.36, 0.24), COLOR.rgb, contrast);
	COLOR.rgb = mix(base, night_ink, night_mix);
}
