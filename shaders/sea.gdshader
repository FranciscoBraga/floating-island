shader_type canvas_item;
// Mar cartunesco: duas cores, cristas de onda e brilhos que acompanham a câmera.
// À noite o mar reflete o céu (estrelas e a lua); com chuva aparecem anéis das gotas.
uniform vec4 sea : source_color = vec4(0.22, 0.78, 0.85, 1.0);
uniform vec4 deep : source_color = vec4(0.12, 0.56, 0.72, 1.0);
uniform vec2 cam_pos = vec2(0.0);
uniform float zoom = 1.0;
uniform vec2 screen = vec2(720.0, 1280.0);
uniform float night = 0.0;
uniform float rain = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 p = (UV - 0.5) * screen / zoom + cam_pos;
	float n = sin(p.x * 0.002 + TIME * 0.2) * sin(p.y * 0.0017 - TIME * 0.15);
	vec3 col = mix(deep.rgb, sea.rgb, 0.55 + 0.45 * n);
	// faixas suaves de cor (estilo desenho)
	float band = floor((0.5 + 0.5 * n) * 4.0) / 4.0;
	col = mix(col, mix(deep.rgb, sea.rgb, band), 0.12);
	// cristas de onda
	float w = sin(p.y * 0.05 + sin(p.x * 0.02 + TIME * 0.6) * 1.6 + TIME * 1.0) * sin(p.x * 0.013 - p.y * 0.004 + TIME * 0.3);
	float crest = smoothstep(0.965, 0.99, w) * (0.55 + 0.45 * sin(p.x * 0.018 + TIME));
	// brilhos do sol (somem à noite)
	vec2 g = floor(p / 110.0);
	float h = hash(g);
	vec2 f = fract(p / 110.0) - 0.5 - (vec2(h, hash(g + 3.1)) - 0.5) * 0.6;
	float sp = smoothstep(0.05, 0.0, length(f * vec2(1.0, 2.2))) * step(0.72, h) * (0.5 + 0.5 * sin(TIME * 3.0 + h * 20.0));
	col += vec3(1.0) * (crest * 0.25 * (1.0 - night * 0.5) + sp * 0.55 * (1.0 - night));

	if (night > 0.01) {
		// reflexo das estrelas: o céu fica longe, então anda mais devagar que o mar (parallax)
		vec2 sp2 = p * 0.35 + vec2(sin(p.y * 0.03 + TIME * 1.2) * 3.0, 0.0);
		vec2 sg = floor(sp2 / 46.0);
		float sh = hash(sg + 17.0);
		vec2 sf = fract(sp2 / 46.0) - 0.5 - (vec2(sh, hash(sg + 9.3)) - 0.5) * 0.7;
		float twinkle = 0.55 + 0.45 * sin(TIME * (2.0 + sh * 4.0) + sh * 40.0);
		float star = smoothstep(0.09, 0.0, length(sf * vec2(1.0, 1.4))) * step(0.66, sh) * twinkle;
		col += vec3(0.85, 0.92, 1.0) * star * 1.1 * night;
		// reflexo da lua: coluna de luz partida pelas ondas, presa à tela (lua no céu, em cima à direita)
		vec2 sc = UV * screen;
		float mx = screen.x * 0.74;
		float wob = sin(sc.y * 0.09 + TIME * 2.2) * (8.0 + sc.y * 0.02);
		float col_w = 24.0 + sc.y * 0.05;
		// pedacinhos de luz soltos, como o brilho da lua nas ondas
		vec2 cell = vec2(floor((sc.x - mx + wob) / 14.0), floor(sc.y / 9.0));
		float glint = step(0.55, hash(cell + floor(TIME * 3.0) * 0.37));
		float beam = smoothstep(col_w, 0.0, abs(sc.x - mx + wob));
		float fade = smoothstep(0.12, 0.3, UV.y) * (1.0 - smoothstep(0.7, 1.0, UV.y));
		col += vec3(0.95, 0.95, 0.8) * beam * (0.25 + glint * 0.75) * fade * 0.22 * night;
		// a lua refletida, tremendo com as ondas
		vec2 md = (sc - vec2(mx + wob * 0.4, screen.y * 0.22)) / vec2(1.0, 0.6);
		float moon = smoothstep(30.0, 26.0, length(md));
		float halo = smoothstep(90.0, 20.0, length(md));
		col += vec3(0.5, 0.55, 0.6) * halo * 0.25 * night;
		col = mix(col, vec3(1.0, 0.98, 0.86), moon * 0.75 * night);
	}

	if (rain > 0.01) {
		// anéis das gotas de chuva batendo na água
		vec2 rg = floor(p / 70.0);
		float rh = hash(rg + 5.0);
		vec2 rc = (vec2(rh, hash(rg + 2.7)) * 0.6 + 0.2) * 70.0;
		float ph = fract(TIME * (0.8 + rh) + rh * 7.0);
		float dist = length(mod(p, 70.0) - rc);
		float ring = smoothstep(2.0, 0.0, abs(dist - ph * 22.0)) * (1.0 - ph) * step(0.45, rh);
		col += vec3(1.0) * ring * 0.35 * rain;
		col = mix(col, col * vec3(0.85, 0.88, 0.92), rain * 0.3);
	}
	COLOR = vec4(col, 1.0);
}
