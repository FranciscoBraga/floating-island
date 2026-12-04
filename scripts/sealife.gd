extends Node2D
## Vida embaixo d'água: sombras de tubarões, tubarões-martelo, baleias, lulas, tartarugas,
## garoupas e cardumes passando sob o mar. As silhuetas (feitas no Gemini) são cortadas em
## fatias e o corpo ondula: a cauda balança mais que a cabeça, a lula pulsa e a tartaruga rema.
## Os cardumes podem soltar um peixe que pula na ilha (main.gd cuida do pulo).

var creatures: Array = []   # {"kind", "pos", "vel", "t", "size", "cd", "fish": Array}
var view := Rect2(-640, -360, 1280, 720)
var focus := Vector2.ZERO   # posição da ilha (os cardumes nascem perto da faixa dela)
var night := 0.0
var _filled := false

# quantos de cada bicho ficam por perto, e se é raro (demora para voltar)
const WANT := {"tubarao": 1, "martelo": 1, "baleia": 1, "cardume": 3, "lula": 1, "tartaruga": 1, "garoupa": 1}
const RARE := {"baleia": 0.15, "tartaruga": 0.35, "martelo": 0.4}
# por bicho: comprimento (px), velocidade, escuridão da sombra, balanço do corpo, ritmo do balanço
const INFO := {
	"tubarao": {"len": 170.0, "speed": 70.0, "alpha": 0.26, "wag": 0.10, "freq": 5.0},
	"martelo": {"len": 160.0, "speed": 62.0, "alpha": 0.26, "wag": 0.11, "freq": 5.5},
	"baleia": {"len": 420.0, "speed": 32.0, "alpha": 0.17, "wag": 0.05, "freq": 2.0},
	"cardume": {"len": 30.0, "speed": 38.0, "alpha": 0.30, "wag": 0.22, "freq": 9.0},
	"lula": {"len": 130.0, "speed": 45.0, "alpha": 0.24, "wag": 0.06, "freq": 3.0},
	"tartaruga": {"len": 105.0, "speed": 24.0, "alpha": 0.25, "wag": 0.02, "freq": 2.5},
	"garoupa": {"len": 95.0, "speed": 26.0, "alpha": 0.25, "wag": 0.12, "freq": 4.0},
}


func _process(delta: float) -> void:
	for c in creatures:
		c["t"] += delta
		c["cd"] = max(0.0, c["cd"] - delta)
		var v: Vector2 = c["vel"]
		if c["kind"] == "lula":
			# lula nada por jatos: um impulso forte e depois desliza
			v *= 0.35 + 1.4 * pow(max(0.0, sin(c["t"] * 2.2)), 2.0)
		c["pos"] += v * delta
		if c["kind"] in ["cardume", "garoupa", "tartaruga"]:
			# muda de rumo devagar, como se procurasse comida
			c["vel"] = c["vel"].rotated(sin(c["t"] * 0.4 + c["size"] * 7.0) * 0.12 * delta)
	var far := view.grow(max(view.size.x, view.size.y) * 0.6)
	creatures = creatures.filter(func(c): return far.has_point(c["pos"]))
	for kind in WANT:
		var n := creatures.filter(func(c): return c["kind"] == kind).size()
		for i in WANT[kind] - n:
			if RARE.has(kind) and _filled and randf() > delta * RARE[kind]:
				continue  # bicho raro: demora para aparecer de novo
			_spawn(kind, not _filled)
	_filled = true
	queue_redraw()


func _spawn(kind: String, inside: bool) -> void:
	var c := {"kind": kind, "t": randf() * 10.0, "cd": 0.0, "size": randf_range(0.85, 1.2)}
	var speed: float = INFO[kind]["speed"]
	var pos: Vector2
	var dir: Vector2
	if inside:
		pos = view.position + Vector2(randf(), randf()) * view.size
		dir = Vector2.RIGHT.rotated(randf() * TAU)
	else:
		# nasce fora da tela e atravessa
		var side := randi() % 4
		var m := 260.0
		match side:
			0: pos = Vector2(randf_range(view.position.x, view.end.x), view.position.y - m)
			1: pos = Vector2(view.end.x + m, randf_range(view.position.y, view.end.y))
			2: pos = Vector2(randf_range(view.position.x, view.end.x), view.end.y + m)
			_: pos = Vector2(view.position.x - m, randf_range(view.position.y, view.end.y))
		var aim := view.get_center() + Vector2(randf_range(-0.3, 0.3) * view.size.x, randf_range(-0.3, 0.3) * view.size.y)
		if kind == "cardume":
			aim.y = focus.y + randf_range(-140.0, 140.0)  # passa perto da ilha
		dir = (aim - pos).normalized()
	c["pos"] = pos
	c["vel"] = dir * speed * randf_range(0.8, 1.2)
	if kind == "cardume":
		var fish := []
		for i in randi_range(12, 18):
			fish.append({"off": Vector2(randf_range(-70, 70), randf_range(-38, 38)), "ph": randf() * TAU,
				"s": randf_range(0.8, 1.2)})
		c["fish"] = fish
	creatures.append(c)


## Cardumes perto de um ponto do mundo (para o peixe pular na ilha).
func school_near(p: Vector2, dist: float) -> Dictionary:
	for c in creatures:
		if c["kind"] == "cardume" and c["cd"] <= 0.0 and c["pos"].distance_to(p) < dist:
			return c
	return {}


# ---------- desenho das sombras ----------

func _tint(alpha: float) -> Color:
	return Color(0.02, 0.13, 0.24, 1.0).lerp(Color(0.0, 0.03, 0.08, 1.0), night) * Color(1, 1, 1, alpha)


## Silhueta (máscara branca, cabeça para a direita) cortada em fatias que ondulam.
## A onda corre da cabeça para a cauda e cresce em direção à cauda.
## stretch estica o corpo (x) e alarga (y); bend_from: a partir de onde (0 = cabeça) o corpo dobra.
func _draw_bent(tx: Texture2D, pos: Vector2, ang: float, length: float, col: Color, t: float,
		wag: float, freq: float, segs: int, stretch := Vector2.ONE, bend_from := 0.0) -> void:
	var sz := tx.get_size()
	var L := length * stretch.x
	var H := length * sz.y / sz.x * stretch.y
	draw_set_transform(pos, ang, Vector2.ONE)
	var cols := PackedColorArray([col, col, col, col])
	var prev_x := 0.0
	var prev_y := 0.0
	for i in segs + 1:
		var u := float(i) / segs            # 0 = cauda (esquerda da imagem), 1 = cabeça
		var s := 1.0 - u                    # distância da cabeça
		var b: float = max(0.0, (s - bend_from) / max(0.01, 1.0 - bend_from))
		var x := (u - 0.5) * L
		var y := sin(t * freq - s * 3.2) * wag * length * b * b
		if i > 0:
			var u0 := float(i - 1) / segs
			var pts := PackedVector2Array([Vector2(prev_x, prev_y - H * 0.5), Vector2(x, y - H * 0.5),
				Vector2(x, y + H * 0.5), Vector2(prev_x, prev_y + H * 0.5)])
			var uvs := PackedVector2Array([Vector2(u0, 0), Vector2(u, 0), Vector2(u, 1), Vector2(u0, 1)])
			draw_polygon(pts, cols, uvs, tx)
		prev_x = x
		prev_y = y
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Corpo alongado visto de cima (nariz em +x), com a cauda balançando (sem imagem).
func _body(L: float, W: float, t: float, wag: float, nose: float) -> PackedVector2Array:
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var n := 14
	for i in n + 1:
		var u := float(i) / n                     # 0 = nariz, 1 = cauda
		var x := L * 0.5 - u * L
		var w := W * pow(sin(PI * clamp(u * 0.92 + 0.04, 0.0, 1.0)), nose) * (1.0 - u * 0.55)
		var y := sin(t * 5.0 - u * 3.0) * wag * u * u
		top.append(Vector2(x, y - w))
		bot.append(Vector2(x, y + w))
	bot.reverse()
	top.append_array(bot)
	return top


func _tail_y(t: float, wag: float) -> float:
	return sin(t * 5.0 - 3.0) * wag


func _draw_creature(c: Dictionary) -> void:
	var kind: String = c["kind"]
	var info: Dictionary = INFO[kind]
	var L: float = info["len"] * c["size"]
	var col := _tint(info["alpha"])
	var ang: float = c["vel"].angle()
	var t: float = c["t"]
	var tx := G.tex("sombra_" + kind)
	if tx == null:
		_draw_fallback(c, L, col, ang, t)
		return
	match kind:
		"lula":
			# o jato: o manto encolhe e estica, e os braços ondulam atrás
			var jet := pow(max(0.0, sin(t * 2.2)), 2.0)
			_draw_bent(tx, c["pos"], ang, L, col, t, info["wag"] + jet * 0.04, info["freq"], 12,
				Vector2(1.0 + jet * 0.12, 1.0 - jet * 0.12), 0.45)
		"tartaruga":
			# rema devagar: o corpo alarga e estreita com as nadadeiras, e ela balança
			var stroke := sin(t * info["freq"])
			_draw_bent(tx, c["pos"], ang + stroke * 0.06, L, col, t, info["wag"], info["freq"], 6,
				Vector2(1.0, 1.0 + stroke * 0.08))
		_:
			_draw_bent(tx, c["pos"], ang, L, col, t, info["wag"], info["freq"], 10)


## Desenho em código para quando a imagem não existe.
func _draw_fallback(c: Dictionary, L: float, col: Color, ang: float, t: float) -> void:
	draw_set_transform(c["pos"], ang, Vector2.ONE)
	match c["kind"]:
		"baleia":
			for s in [-1.0, 1.0]:
				var fl: float = sin(t * 2.0) * 0.15 * s
				var base := Vector2(L * 0.12, s * L * 0.1)
				draw_colored_polygon(PackedVector2Array([base, base + Vector2(-L * 0.2, s * L * 0.22).rotated(fl),
					base + Vector2(-L * 0.26, s * L * 0.2).rotated(fl), base + Vector2(-L * 0.1, 0)]), col)
			draw_colored_polygon(_body(L, L * 0.14, t, L * 0.04, 0.45), col)
		"tartaruga":
			draw_circle(Vector2.ZERO, L * 0.3, col)
			draw_circle(Vector2(L * 0.38, 0), L * 0.1, col)
		_:
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([Vector2(L * 0.12, s * L * 0.06), Vector2(-L * 0.12, s * L * 0.26),
					Vector2(-L * 0.04, s * L * 0.07)]), col)
			draw_colored_polygon(_body(L, L * 0.1, t * 1.6, L * 0.07, 0.7), col)
			var tb := Vector2(-L * 0.5, _tail_y(t * 1.6, L * 0.07))
			draw_colored_polygon(PackedVector2Array([tb + Vector2(6, 0), tb + Vector2(-L * 0.16, -L * 0.15),
				tb + Vector2(-L * 0.08, 0), tb + Vector2(-L * 0.16, L * 0.15)]), col)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _draw_school(c: Dictionary) -> void:
	var col := _tint(INFO["cardume"]["alpha"])
	var ang: float = c["vel"].angle()
	var swirl: float = sin(c["t"] * 0.6) * 0.25
	var ftx := G.tex("sombra_peixe")
	for f in c["fish"]:
		var off: Vector2 = f["off"].rotated(swirl) + Vector2(sin(c["t"] * 1.3 + f["ph"]) * 8.0, cos(c["t"] * 1.1 + f["ph"]) * 5.0)
		var p: Vector2 = c["pos"] + off.rotated(ang)
		if ftx:
			_draw_bent(ftx, p, ang, INFO["cardume"]["len"] * f["s"], col, c["t"] + f["ph"], INFO["cardume"]["wag"],
				INFO["cardume"]["freq"], 4)
			continue
		draw_set_transform(p, ang + sin(c["t"] * 8.0 + f["ph"]) * 0.25, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(4, -5), Vector2(-7, -3), Vector2(-14, -6),
			Vector2(-11, 0), Vector2(-14, 6), Vector2(-7, 3), Vector2(4, 5)]), col)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# brilho de bolhinhas indica que dá para pegar peixe aqui
	if c["cd"] <= 0.0:
		for i in 3:
			var bt := fmod(c["t"] * 0.8 + i * 0.33, 1.0)
			var bp: Vector2 = c["pos"] + Vector2((i - 1) * 26, 10 - bt * 30)
			draw_arc(bp, 3 + bt * 4, 0, TAU, 10, Color(1, 1, 1, 0.45 * (1.0 - bt)), 2, true)


func _draw() -> void:
	# os grandes primeiro (mais fundos), depois os médios e por fim os cardumes
	for kind in ["baleia", "tubarao", "martelo", "tartaruga", "lula", "garoupa", "cardume"]:
		for c in creatures:
			if c["kind"] != kind:
				continue
			if kind == "cardume":
				_draw_school(c)
			else:
				_draw_creature(c)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
