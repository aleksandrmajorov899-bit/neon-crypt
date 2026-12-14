shader_type canvas_item;
// Анимированный пол «микросхемы»: мелкая и крупная сетка, мягкое свечение линий,
// бегущие по дорожкам световые импульсы и мигающие ячейки.
// Координаты берутся мировые, поэтому узор непрерывен между комнатами и коридорами.

uniform vec4 base_color : source_color = vec4(0.02, 0.04, 0.08, 1.0);
uniform vec4 grid_color : source_color = vec4(0.1, 0.3, 0.55, 1.0);
uniform vec4 pulse_color : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform bool detail = true;   // false — облегчённый пол для слабых устройств

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// Мелкая сетка 32 px
	vec2 f = fract(world / 32.0);
	vec2 d = min(f, 1.0 - f) * 32.0;
	float dmin = min(d.x, d.y);
	float line = 1.0 - smoothstep(0.0, 1.2, dmin);

	// Крупная сетка 128 px — «дорожки»
	vec2 f4 = fract(world / 128.0);
	vec2 d4 = min(f4, 1.0 - f4) * 128.0;
	float trace_h = 1.0 - smoothstep(0.0, 2.0, d4.y);
	float trace_v = 1.0 - smoothstep(0.0, 2.0, d4.x);
	float trace_glow = 1.0 - smoothstep(0.0, 10.0, min(d4.x, d4.y));

	// Импульсы, бегущие по дорожкам
	float row = floor(world.y / 128.0 + 0.5);
	float col = floor(world.x / 128.0 + 0.5);
	float ph = fract(world.x / 700.0 - TIME * (0.18 + 0.12 * hash(vec2(row, 3.0))) + hash(vec2(row, 1.0)));
	float pv = fract(world.y / 700.0 - TIME * (0.18 + 0.12 * hash(vec2(col, 5.0))) + hash(vec2(col, 2.0)));
	float pulse = trace_h * pow(smoothstep(0.75, 1.0, ph), 3.0) * step(0.55, hash(vec2(row, 9.0)))
		+ trace_v * pow(smoothstep(0.75, 1.0, pv), 3.0) * step(0.55, hash(vec2(col, 11.0)));

	// Мигающие ячейки (только в детальном режиме)
	float lit = 0.0;
	if (detail) {
		vec2 cell = floor(world / 32.0);
		float h = hash(cell);
		lit = step(0.965, h) * (0.5 + 0.5 * sin(TIME * (1.0 + h * 3.0) + h * 40.0));
	}

	vec3 c = base_color.rgb;
	c += grid_color.rgb * line * 0.35;
	c += grid_color.rgb * trace_glow * 0.12;
	c += grid_color.rgb * (trace_h + trace_v) * 0.55;
	c += grid_color.rgb * lit * 0.22;
	c += pulse_color.rgb * pulse * 1.1;
	COLOR = vec4(c, 1.0);
}
