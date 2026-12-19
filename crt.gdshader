shader_type canvas_item;
// Kineskop starego terminala: caly obraz gry przechodzi przez ten shader.
// Parametry "glitch" i "dim" ustawia main.gd (obecnosc, brak zasilania).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

uniform float curvature = 0.02;      // wygiecie szkla (trzymaj male: przesuwa obraz wzgledem myszy)
uniform float scan_strength = 0.22;  // sila linii skanowania
uniform float scan_lines = 240.0;    // liczba linii na wysokosc ekranu
uniform float glow = 0.5;            // poswiata fosforu
uniform float grain = 0.045;         // ziarno
uniform float aberration = 0.0011;   // rozjazd kolorow
uniform float glitch = 0.0;          // 0..1: zaklocenia obrazu
uniform float dim = 0.0;             // 0..1: przygasniecie (brak zasilania)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	uv += c * dot(c, c) * curvature * 2.0;

	// zaklocenia: losowe poziome pasy przesuwaja sie w bok
	float row = floor(uv.y * 80.0);
	float tick = floor(TIME * 20.0);
	float pick = step(1.0 - glitch * 0.4, hash(vec2(row, tick)));
	uv.x += pick * (hash(vec2(tick, row)) - 0.5) * 0.09 * glitch;
	// i powolne falowanie calego obrazu
	uv.x += sin(uv.y * 40.0 + TIME * 9.0) * 0.0015 * glitch;

	float ab = aberration + glitch * 0.004;
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(ab, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(ab, 0.0)).b;

	// poswiata: usrednione sasiedztwo w dwoch promieniach
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 g = vec3(0.0);
	g += texture(screen_tex, uv + vec2( 3.0,  0.0) * px).rgb;
	g += texture(screen_tex, uv + vec2(-3.0,  0.0) * px).rgb;
	g += texture(screen_tex, uv + vec2( 0.0,  3.0) * px).rgb;
	g += texture(screen_tex, uv + vec2( 0.0, -3.0) * px).rgb;
	g += texture(screen_tex, uv + vec2( 5.0,  5.0) * px).rgb * 0.7;
	g += texture(screen_tex, uv + vec2(-5.0,  5.0) * px).rgb * 0.7;
	g += texture(screen_tex, uv + vec2( 5.0, -5.0) * px).rgb * 0.7;
	g += texture(screen_tex, uv + vec2(-5.0, -5.0) * px).rgb * 0.7;
	g += texture(screen_tex, uv + vec2( 9.0,  0.0) * px).rgb * 0.4;
	g += texture(screen_tex, uv + vec2(-9.0,  0.0) * px).rgb * 0.4;
	g += texture(screen_tex, uv + vec2( 0.0,  9.0) * px).rgb * 0.4;
	g += texture(screen_tex, uv + vec2( 0.0, -9.0) * px).rgb * 0.4;
	col += (g / 8.4) * glow;

	// linie skanowania i wolno przesuwajacy sie jasniejszy pas
	float sl = 0.5 + 0.5 * sin(uv.y * scan_lines * 6.28318);
	col *= 1.0 - scan_strength * sl;
	col *= 1.0 + 0.045 * sin((uv.y + TIME * 0.13) * 9.42);

	// ziarno i migotanie
	col += (hash(uv * vec2(1280.0, 720.0) + fract(TIME) * 61.0) - 0.5) * (grain + glitch * 0.08);
	float flick = 0.012 + dim * 0.05 + glitch * 0.03;
	col *= 1.0 + flick * sin(TIME * 53.0) * sin(TIME * 7.3);

	// brak zasilania: ekran przygasa
	col *= 1.0 - dim * 0.45;

	// winieta i krawedz szkla
	col *= clamp(1.0 - dot(c, c) * 1.15, 0.0, 1.0);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		col = vec3(0.0);
	}
	COLOR = vec4(col, 1.0);
}
