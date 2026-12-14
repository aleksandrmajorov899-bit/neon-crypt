shader_type canvas_item;
// «Цифровая бездна» за пределами комнат: падающие столбцы символов (как поток данных)
// и редкие звёзды. Сдвигается медленнее камеры — эффект глубины (параллакс).

uniform vec4 tint : source_color = vec4(0.2, 0.85, 1.0, 1.0);
uniform vec4 bg : source_color = vec4(0.008, 0.012, 0.03, 1.0);
uniform vec2 cam = vec2(0.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = FRAGCOORD.xy + cam * 0.35;
	vec2 cell = floor(p / vec2(14.0, 18.0));
	vec2 f = fract(p / vec2(14.0, 18.0));
	float colh = hash(vec2(cell.x, 7.0));
	// падающая «голова» столбца
	float speed = 4.0 + colh * 8.0;
	float head = fract(-cell.y / 40.0 + TIME * speed / 40.0 + colh);
	float trail = pow(head, 6.0) * step(0.45, colh);
	// символ: случайный узор 3x5 «пикселей», иногда меняется
	vec2 g = floor(f * vec2(3.0, 5.0));
	float glyph = step(0.5, hash(cell * 3.1 + g + floor(TIME * 3.0 * colh)));
	float inside = step(0.15, f.x) * step(f.x, 0.85) * step(0.1, f.y) * step(f.y, 0.9);
	vec3 c = bg.rgb + tint.rgb * glyph * inside * trail * 0.35;
	// звёзды дальнего слоя
	vec2 sp = FRAGCOORD.xy + cam * 0.1;
	float star = step(0.9985, hash(floor(sp / 3.0)));
	c += vec3(star) * (0.4 + 0.4 * sin(TIME * 2.0 + hash(floor(sp / 3.0)) * 50.0));
	COLOR = vec4(c, 1.0);
}
