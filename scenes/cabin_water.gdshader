shader_type canvas_item;
render_mode unshaded;

// 舱内伪动态水体：每格填充分数来自逻辑层，本着色器只在格内做表现，
// 因而 L 形分舱、重力逐行填充与按格裁切边界零溢出。
uniform sampler2D fill_tex : filter_nearest, repeat_disable;
uniform vec2 tex_size = vec2(1.0);
uniform float cell_size = 64.0;
uniform float elapsed = 0.0;
uniform float energy = 0.0;
uniform vec4 water_light : source_color;
uniform vec4 water_warn : source_color;
uniform vec4 water_danger : source_color;
uniform vec4 foam_color : source_color;
uniform vec4 ink_color : source_color;
uniform float warn_threshold = 0.30;
uniform float danger_threshold = 0.65;

float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec2 p = UV * tex_size * cell_size;
	vec2 cell = floor(p / cell_size);
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= tex_size.x || cell.y >= tex_size.y) {
		discard;
	}
	// R = 渲染填充比例，G = 分舱水位，B = 是否暴露水面，A = 蹚水局部增强。
	vec4 data = texture(fill_tex, (cell + 0.5) / tex_size);
	float fill = data.r;
	if (fill <= 0.002) {
		discard;
	}
	float level = data.g;
	float exposed = step(0.5, data.b);
	float wading = data.a;
	vec2 local = p - cell * cell_size;
	float ly = local.y / cell_size;

	// 暴露水面：风暴/摇晃/蹚水时波幅与频率平滑增强。
	float amp_px = 1.0 + 2.2 * energy + 3.0 * wading + 0.8 * exposed;
	float speed = 1.5 + 1.1 * energy + 1.2 * wading;
	float wave = (sin(local.x * 0.16 + elapsed * speed + cell.x * 1.7)
		+ 0.55 * sin(local.x * 0.29 - elapsed * speed * 0.63 + cell.y * 0.9)) * 0.5;
	float surface = 1.0 - fill;
	if (exposed > 0.5) {
		surface += wave * amp_px / cell_size;
	}
	surface = clamp(surface, 0.0, 1.0);
	if (ly < surface) {
		discard;
	}

	float depth_px = (ly - surface) * cell_size;
	float level_warn = smoothstep(warn_threshold - 0.02, warn_threshold + 0.02, level);
	float level_danger = smoothstep(danger_threshold - 0.02, danger_threshold + 0.02, level);
	vec4 base = mix(water_light, water_warn, level_warn);
	base = mix(base, water_danger, level_danger);

	// 顶浅底深：上方略亮且更通透，越靠近舱底越沉。
	float vertical = clamp((ly - surface) / max(fill, 0.001), 0.0, 1.0);
	vec3 col = mix(base.rgb * 1.10 + vec3(0.018), base.rgb * 0.82, smoothstep(0.0, 1.0, vertical));
	float alpha = base.a * (0.84 + 0.18 * vertical);

	// 极低透明度的浮世绘青海波纹，随时间极缓水平漂移。
	float scale = 24.0;
	vec2 sp = vec2(p.x + elapsed * 1.6, p.y);
	float row = floor(sp.y / (scale * 0.55));
	float offset = mod(row, 2.0) * scale * 0.5;
	vec2 tile = vec2(mod(sp.x + offset, scale) - scale * 0.5,
		mod(sp.y, scale * 0.55) - scale * 0.55 * 0.5);
	float radius = length(tile);
	float ring = abs(fract(radius / (scale * 0.18)) - 0.5);
	float pattern = (1.0 - smoothstep(0.03, 0.18, ring)) * (1.0 - smoothstep(scale * 0.16, scale * 0.62, radius));
	col = mix(col, foam_color.rgb, 0.055 * pattern);
	alpha = min(alpha + 0.022 * pattern, 0.70);

	// 稀疏缓慢上浮的水墨小气泡，接近水面自动淡出。
	float bubble_gate = step(0.35, hash21(cell + vec2(5.1, 2.7)));
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float bxh = hash21(cell + vec2(fi + 1.0, 9.1));
		float byh = hash21(cell + vec2(3.7, fi + 4.2));
		float speed_b = 0.04 + 0.035 * hash21(cell + vec2(fi + 7.0, 1.3));
		float phase = fract(elapsed * speed_b + byh);
		float water_height = fill * cell_size;
		float by = cell_size - phase * water_height;
		float bx = cell_size * (0.16 + 0.68 * bxh);
		float bubble_r = 0.9 + 1.2 * hash21(cell + vec2(fi + 11.0, 6.6));
		float bd = length(local - vec2(bx, by));
		float shell = (1.0 - smoothstep(bubble_r - 0.2, bubble_r + 0.9, bd))
			- 0.55 * (1.0 - smoothstep(bubble_r - 1.0, bubble_r - 0.2, bd));
		float fade = smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.84, 1.0, phase)) * bubble_gate;
		col = mix(col, ink_color.rgb, 0.18 * clamp(shell, 0.0, 1.0) * fade);
	}

	// 水面白沫线：只出现在暴露顶边，始终留在本格内。
	float line = step(0.5, exposed) * (1.0 - smoothstep(0.0, 2.6, depth_px));
	float crest = 0.55 + 0.45 * sin(local.x * 0.35 + elapsed * (2.6 + 1.8 * energy) + cell.x * 2.1);
	col = mix(col, foam_color.rgb, 0.50 * line * crest);
	alpha = max(alpha, 0.60 * line * crest);
	COLOR = vec4(col, clamp(alpha, 0.0, 0.72));
}
