shader_type canvas_item;
// Пост-обработка игрового мира:
//  - ударные волны (до 4 одновременно) — искажение картинки кольцом;
//  - хроматическая аберрация (расслоение цветов при уроне);
//  - сканлайны «старого монитора», виньетка, цветная вспышка при уроне.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float aberration = 0.0;
uniform float vignette = 0.5;
uniform float scanlines = 0.07;
uniform vec4 flash_color = vec4(1.0, 0.2, 0.3, 0.0);
uniform vec4 waves[4];      // xy — центр (UV экрана), z — радиус, w — сила
uniform float aspect = 1.777;

void fragment() {
	vec2 uv = SCREEN_UV;
	// Ударные волны: сдвигаем UV от центра в узком кольце
	for (int i = 0; i < 4; i++) {
		vec4 w = waves[i];
		if (w.w <= 0.0) continue;
		vec2 d = (uv - w.xy) * vec2(aspect, 1.0);
		float dist = length(d);
		float ring = 1.0 - smoothstep(0.0, 0.06, abs(dist - w.z));
		uv -= normalize(d + 0.0001) / vec2(aspect, 1.0) * ring * w.w * 0.028;
	}
	vec2 dir = uv - 0.5;
	float ab = aberration + 0.0012;
	vec3 col;
	col.r = texture(screen_tex, uv + dir * ab).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - dir * ab).b;

	float line = sin(SCREEN_UV.y * 720.0 * 3.14159) * 0.5 + 0.5;
	col *= 1.0 - scanlines * line;

	float v = smoothstep(0.95, 0.25, length((SCREEN_UV - 0.5) * vec2(1.1, 1.0)));
	col *= mix(1.0 - vignette, 1.0, v);
	col = mix(col, flash_color.rgb, flash_color.a * (1.0 - v * 0.7));
	COLOR = vec4(col, 1.0);
}
