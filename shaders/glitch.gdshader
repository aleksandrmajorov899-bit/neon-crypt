shader_type canvas_item;
// Глитч-переход между секторами: картинка «рвётся» полосами, цвета расслаиваются,
// появляется цифровой шум; на пике — чёрный экран.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	if (amount <= 0.001) {
		discard;
	}
	vec2 uv = SCREEN_UV;
	float band = floor(uv.y * 28.0);
	float tick = floor(TIME * 24.0);
	float shift = (hash(band * 1.31 + tick) - 0.5) * 0.25 * amount * step(0.35, hash(band * 7.7 + tick));
	uv.x = fract(uv.x + shift);
	float split = 0.025 * amount;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(split, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(split, 0.0)).b;
	c += (hash(dot(floor(FRAGCOORD.xy / 3.0), vec2(12.9898, 78.233)) + tick) - 0.5) * 0.35 * amount;
	c = mix(c, vec3(0.0), smoothstep(0.55, 0.95, amount));
	COLOR = vec4(c, 1.0);
}
