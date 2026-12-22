shader_type canvas_item;
// 把摊平的字按透视贴到照片里的招牌上，像旧油墨一样压在木板上。只在合成时跑一次。
uniform sampler2D words : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear, repeat_enable;
uniform mat3 to_board;
uniform vec2 photo_size;
uniform vec4 light = vec4(0.0);  // 深色招牌用的浅色字；a 是 0 就用深色墨
uniform float worn = 1.0;  // 1 掉漆，0 新招牌
const vec3 INK = vec3(48.0, 34.0, 30.0) / 255.0 * 1.3;
const float STRENGTH = 0.88;

float ink_at(vec2 px) {
	vec3 p = to_board * vec3(px, 1.0);
	vec2 at = p.xy / p.z;
	if (p.z <= 0.0 || at.x < 0.0 || at.y < 0.0 || at.x > 1.0 || at.y > 1.0) {
		return 0.0;
	}
	// 大中小三层杂点，决定哪里掉色
	float n = 0.5 * textureLod(grain, at * vec2(0.12), 0.0).r + 0.3 * textureLod(grain, at * vec2(0.4), 0.0).r + 0.2 * textureLod(grain, at, 0.0).r;
	float wear = clamp(1.25 - clamp((n - 0.5) * 3.0, 0.0, 1.0), 0.35, 1.0);
	return textureLod(words, at, 0.0).r * mix(1.0, wear, worn);
}

void fragment() {
	// 在一个像素周围多取几点求平均：既抗锯齿，又带一点点模糊，字不会比照片更清楚
	vec2 px = UV * photo_size;
	float sum = 0.0;
	float total = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 off = vec2(float(x), float(y)) * 0.4;
			float w = exp(-dot(off, off) / (2.0 * 0.53 * 0.53));
			sum += ink_at(px + off) * w;
			total += w;
		}
	}
	float m = sum / total * STRENGTH;
	vec3 photo = texture(TEXTURE, UV).rgb;
	COLOR = vec4(mix(photo * mix(vec3(1.0), INK, m), mix(photo, light.rgb, m), light.a), 1.0);
}
