shader_type canvas_item;
render_mode unshaded;

uniform vec4 zenith : source_color;
uniform vec4 paper : source_color;
uniform vec4 cloud : source_color;
uniform vec4 disc : source_color;
uniform vec4 mist : source_color;
uniform vec4 shoal : source_color;
uniform vec4 ocean : source_color;
uniform vec4 abyss : source_color;
uniform vec4 ink : source_color;
uniform vec4 foam : source_color;

uniform bool foreground;
uniform bool portholes;
uniform float opacity;
uniform float drift;
uniform float grain;
uniform vec2 extent;
uniform vec4 phase;
// x 镜头偏移、y 基线、z 波长、w 波幅（世界像素）
uniform vec4 far_wave;
uniform vec4 mid_wave;
uniform vec4 near_wave;
uniform vec4 front_wave;
// 圆舷窗背海：严格绑定第 4 前浪的实时水线与世界高度。
uniform vec4 porthole_wave;
uniform sampler2D cabin_mask : filter_nearest, repeat_disable;
uniform vec2 cabin_origin;
uniform vec2 cabin_mask_size;
uniform float cabin_cell_size;

float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
	           mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}

float edge(float d) {
	return 1.0 - smoothstep(-0.75, 0.75, d);
}

// fract(cell) 收口参数：外墙立柱横向延伸宽度与水体舱底线纵向压低过渡宽度（世界像素）。
const float WALL_PILLAR_PX = 7.0;
const float BODY_CLOSE_WIDTH_PX = 34.0;

float cabin_at(vec2 cell_index) {
	if (cell_index.x < 0.0 || cell_index.y < 0.0 ||
		cell_index.x >= cabin_mask_size.x || cell_index.y >= cabin_mask_size.y) {
		return 0.0;
	}
	vec3 m = texture(cabin_mask, (cell_index + 0.5) / cabin_mask_size).rgb;
	return (m.r > 0.5 || m.g > 0.5) ? 1.0 : 0.0;
}

vec3 sky(vec2 p, vec2 uv) {
	float height = max(extent.y * 0.35, far_wave.y);
	float t = clamp(p.y / height, 0.0, 1.0);
	vec3 col = mix(zenith.rgb, paper.rgb, smoothstep(0.0, 0.94, t));
	// 日月不随相机缩放变形。横向云缕在圆盘前掠过。
	vec2 q = (uv - vec2(0.207, 0.266)) * extent / extent.y;
	float r = length(q) * 720.0;
	col = mix(col, disc.rgb, 0.12 * edge(r - 53.0));
	col = mix(col, disc.rgb, edge(r - 46.0));
	vec2 c = vec2(q.x - drift, q.y) * vec2(4.7, 19.0);
	float vapor = noise2(c) * 0.67 + noise2(c * vec2(2.3, 3.6)) * 0.33;
	col = mix(col, cloud.rgb, 0.24 * smoothstep(0.34, 0.77, vapor)
	                       + 0.35 * smoothstep(0.57, 0.63, vapor)
	                       + 0.16 * smoothstep(0.69, 0.71, vapor));
	// 两重远岬，前方留一线雾白。
	float x = (p.x + far_wave.x) / 240.0;
	float shore = noise2(vec2(x, 4.1)) + 0.28 * noise2(vec2(4.0*x, 6.3));
	float h = far_wave.y - p.y;
	col = mix(col, mist.rgb, 0.36 * edge(h - shore * 82.0));
	col = mix(col, mist.rgb, 0.48 * edge(h - noise2(vec2(x*1.6 + 1.2, 2.2)) * 55.0));
	return mix(col, paper.rgb, 0.48 * edge(h - 18.0));
}

// 同一相位雕出不对称浪脊、逐渐散开的版线和断续飞沫。
vec4 breaker(vec2 p, vec4 band, float travel, vec3 top, vec3 base, float body_drop, out float foam_mask) {
	float x = (p.x + band.x) / band.z;
	float a = TAU * (x - travel);
	float secondary = TAU * (0.62 * x + travel);
	float roll = a + 0.53 * sin(a) - 0.36 * cos(a) + 0.24 * sin(secondary);
	float swell = cos(roll) + 0.13 * sin(3.0 * roll) + 0.12 * sin(secondary);
	float y = p.y - band.y;
	// body_drop 将局部水体表面向下压（仅在舱底/外墙收口带内非零），不靠 alpha 羽化。
	float d = y + band.w * swell - body_drop;
	float curl = smoothstep(-0.4, 0.97, swell);
	float teeth = sin(13.0*a + secondary) + 0.48 * sin(25.0*a + 1.3);
	float lip = 2.6 + curl * (5.3 + teeth * 2.1) + sin(6.0*a);
	float ridge = d + curl * teeth * 1.65;
	float coverage = edge(-ridge);
	vec3 col = mix(top, base, smoothstep(0.0, 58.0, d));
	// 水下的弧线随深度变缓，错排成青海波纹。
	float row = floor((y + 16.0) / 32.0);
	vec2 tile = vec2(fract((p.x + band.x) / 75.0 + row*0.5 - travel) - 0.5, fract((y+16.0)/32.0) - 1.38);
	float ring = length(tile * vec2(75.0, 32.0));
	float rings = edge(abs(mod(ring, 5.0) - 2.5) - 0.55) * smoothstep(12.0, 23.0, ring) * edge(ring - 42.0);
	col = mix(col, shoal.rgb, 0.39 * rings * smoothstep(18.0, 58.0, d));
	float cut = y + band.w * swell * exp(-max(0.0, d) / 39.0);
	float stripe = edge(abs(mod(cut + 0.8*sin(5.0*a), 6.0) - 3.0) - 0.65);
	col = mix(col, foam.rgb, stripe * 0.40 * (1.0 - smoothstep(11.0, 49.0, d)));
	col = mix(col, ink.rgb, edge(abs(d - lip - 3.0) - 1.35));
	col = mix(col, foam.rgb, edge(d - lip - 2.0));
	col = mix(col, ink.rgb, edge(ridge - 2.2));
	float spray = length(vec2(sin(a * 8.0) * 5.5, d + 4.5 + 2.8 * sin(a * 5.0)));
	float fleck = edge(spray - 2.15) * curl;
	float lip_foam = edge(d - lip - 2.0);
	foam_mask = max(lip_foam * coverage, fleck);
	return vec4(mix(col, foam.rgb, fleck), max(coverage, fleck));
}

void fragment() {
	vec2 p = UV * extent;
	vec4 result;
	vec2 cell = (p - cabin_origin) / max(cabin_cell_size, 1.0);
	bool inside_mask = all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, cabin_mask_size));
	vec3 mask = inside_mask ? texture(cabin_mask, (floor(cell) + 0.5) / cabin_mask_size).rgb : vec3(0.0);
	if (portholes) {
		if (mask.g < 0.5 || length(fract(cell) - 0.5) > 0.31) {
			discard;
		}
		// 屏蔽 1~3 号背景远浪穿透：前浪未及窗格时只显露天色、远山与地平线。
		float unused_foam = 0.0;
		vec4 water = breaker(p, porthole_wave, phase.w, ocean.rgb, abyss.rgb, 0.0, unused_foam);
		vec3 outside = sky(p, UV);
		result = vec4(mix(outside, water.rgb, water.a), 1.0);
	} else if (foreground) {
		// 红=船舱内腔、绿=圆舷窗；底龙骨不再遮罩，随船壳一起被前浪着色。
		bool masked = inside_mask && (mask.r > 0.5 || mask.g > 0.5);
		if (p.y < front_wave.y - front_wave.w * 1.25 - 12.0) {
			discard;
		}
		vec2 cs = vec2(max(cabin_cell_size, 1.0));
		vec2 cell_local = fract(cell);
		vec2 cell_i = floor(cell);
		// 用 fract(cell) 识别外墙立柱与舱底收口边缘：贴墙水主体在舱底线附近纵向压低，
		// 避免高吃水时大块蓝绿水体竖直撞墙或形成只会 alpha 羽化的竖墙。
		float wall_dist = 1e5;
		float keel_rise = 0.0;
		for (int side = -1; side <= 1; side += 2) {
			vec2 neighbor = cell_i + vec2(float(side), 0.0);
			bool neighbor_cabin = cabin_at(neighbor) > 0.5;
			if (neighbor_cabin != masked) {
				float edge_dist = side < 0 ? cell_local.x * cs.x : (1.0 - cell_local.x) * cs.x;
				if (edge_dist < wall_dist) {
					wall_dist = edge_dist;
					float below_cabin = masked
						? cabin_at(cell_i + vec2(0.0, 1.0))
						: cabin_at(neighbor + vec2(0.0, 1.0));
					keel_rise = below_cabin > 0.5 ? cs.y * 4.0 : (1.0 - cell_local.y) * cs.y;
				}
			}
		}
		float wall_blend = 1.0 - smoothstep(0.0, BODY_CLOSE_WIDTH_PX, wall_dist);
		float foam_mask = 0.0;
		vec4 water = breaker(p, front_wave, phase.w, ocean.rgb, abyss.rgb, keel_rise * wall_blend, foam_mask);
		if (masked) {
			// 舱室内部严格保留 discard 防穿透（家具、船员与积水不被外海覆盖）；
			// 仅允许浪花与飞沫沿外墙立柱做 7px 横向 smoothstep 连续延伸。
			float pillar_extend = 1.0 - smoothstep(0.0, WALL_PILLAR_PX, wall_dist);
			float foam_alpha = pillar_extend * foam_mask * opacity;
			if (foam_alpha <= 0.002) {
				discard;
			}
			result = vec4(foam.rgb, foam_alpha);
		} else {
			result = water;
			result.a *= opacity;
		}
	} else {
		vec3 col = sky(p, UV);
		if (p.y > far_wave.y - far_wave.w * 1.25 - 12.0) {
			float foam_unused = 0.0;
			vec4 far = breaker(p, far_wave, phase.x, mist.rgb, shoal.rgb, 0.0, foam_unused);
			vec4 mid = breaker(p, mid_wave, phase.y, shoal.rgb, ocean.rgb, 0.0, foam_unused);
			vec4 close = breaker(p, near_wave, phase.z, ocean.rgb, abyss.rgb, 0.0, foam_unused);
			col = mix(col, far.rgb, far.a);
			col = mix(col, mid.rgb, mid.a);
			col = mix(col, close.rgb, close.a);
		}
		result = vec4(col, 1.0);
	}
	float fiber = hash21(floor(FRAGCOORD.xy * vec2(0.19, 1.0)));
	float dust = hash21(floor(FRAGCOORD.xy));
	result.rgb += grain * (dust + 0.54 * fiber - 0.77);
	COLOR = result;
}
