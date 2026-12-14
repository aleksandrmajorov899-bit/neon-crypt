shader_type canvas_item;
// Размытие яркой части изображения в маленьком буфере (1/4 экрана).
// Берём 25 соседних пикселей с гауссовыми весами и оставляем только то, что ярче порога.

uniform float threshold = 0.18;
uniform float spread = 1.6;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * spread;
	vec3 sum = vec3(0.0);
	float wsum = 0.0;
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w = exp(-float(x * x + y * y) / 4.5);
			vec3 c = texture(TEXTURE, UV + vec2(float(x), float(y)) * px).rgb;
			sum += max(c - threshold, vec3(0.0)) * w;
			wsum += w;
		}
	}
	COLOR = vec4(sum / wsum, 1.0);
}
