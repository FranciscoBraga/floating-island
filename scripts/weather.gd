extends Node2D
## Camada por cima do mundo: sombras de nuvens tampando o sol, raios caindo,
## o sopro da corrente, as bolinhas brancas dos alvos do pulo e o Tobé voando no pulo.

var main: Node
var clouds: Array = []   # {"pos", "vel", "size", "rot"}
var bolts: Array = []    # {"pts": PackedVector2Array, "branch": PackedVector2Array, "t"}
var gusts: Array = []    # sopros passando com a corrente: {"pos", "t", "life", "size"}
var jumps: Array = []    # Tobé no ar: {"from", "to", "t"}
var wind := Vector2(1, 0.35).normalized()  # direção em que as nuvens andam
var gust_cd := 0.0
var t := 0.0
var cloud_tex: Texture2D

const JUMP_DUR := 0.6


func _ready() -> void:
	cloud_tex = _make_cloud()


## Nuvem macia: vários borrões redondos somados (gerada uma vez, sem imagem externa).
func _make_cloud() -> Texture2D:
	var w := 160
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var blobs := []
	for i in 9:
		blobs.append([Vector2(rng.randf_range(0.25, 0.75) * w, rng.randf_range(0.35, 0.65) * h), rng.randf_range(16.0, 30.0)])
	for y in h:
		for x in w:
			var a := 0.0
			for b in blobs:
				var d: float = Vector2(x, y).distance_to(b[0]) / b[1]
				a += exp(-d * d * 1.6)
			img.set_pixel(x, y, Color(1, 1, 1, clamp(a * 0.8, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	t += delta
	var view: Rect2 = main._view_world()
	_update_clouds(delta, view)
	for b in bolts:
		b["t"] += delta
	bolts = bolts.filter(func(b): return b["t"] < 0.4)
	_update_gusts(delta, view)
	for j in jumps:
		j["t"] += delta
		if j["t"] >= JUMP_DUR:
			main.burst(j["to"], Color(1, 1, 1, 0.9), 14, 180.0, 0.5)
			main.splash(j["to"])
	jumps = jumps.filter(func(j): return j["t"] < JUMP_DUR)
	queue_redraw()


# ---------- nuvens ----------

func _cloud_count() -> int:
	return 3 + int(round(main.rain * 4.0))


func _update_clouds(delta: float, view: Rect2) -> void:
	for c in clouds:
		c["pos"] += c["vel"] * delta
	var far := view.grow(max(view.size.x, view.size.y) * 0.9)
	clouds = clouds.filter(func(c): return far.has_point(c["pos"]))
	var first := clouds.is_empty()
	while clouds.size() < _cloud_count():
		var size: float = randf_range(3.5, 6.5) * (1.0 + main.rain * 0.4)
		var pos: Vector2
		if first:
			pos = view.position + Vector2(randf(), randf()) * view.size
		else:
			# nasce fora da tela, do lado de onde vem o vento
			var back: Vector2 = -wind * (max(view.size.x, view.size.y) * 0.5 + size * 90.0)
			pos = view.get_center() + back + wind.orthogonal() * randf_range(-0.6, 0.6) * view.size.length()
		clouds.append({"pos": pos, "vel": wind * randf_range(22.0, 38.0) * (1.0 + main.rain), "size": size, "rot": randf() * TAU})


# ---------- raios ----------

## Raio do céu até o ponto (coordenadas do mundo). top = altura de onde ele sai.
func strike(at: Vector2, top: float) -> void:
	var pts := PackedVector2Array()
	var start := Vector2(at.x + randf_range(-120, 120), top)
	var n := 9
	for i in n + 1:
		var k := float(i) / n
		var p := start.lerp(at, k)
		if i > 0 and i < n:
			p.x += randf_range(-34, 34)
		pts.append(p)
	var branch := PackedVector2Array()
	var bi := randi_range(3, 5)
	var bp := pts[bi]
	branch.append(bp)
	for i in 3:
		bp += Vector2(randf_range(-50, 50) + 30 * signf(randf() - 0.5), randf_range(40, 70))
		branch.append(bp)
	bolts.append({"pts": pts, "branch": branch, "t": 0.0, "at": at})


# ---------- corrente ----------

func _update_gusts(delta: float, view: Rect2) -> void:
	for g in gusts:
		g["t"] += delta
		g["pos"] += main.current_dir * 260.0 * delta
	gusts = gusts.filter(func(g): return g["t"] < g["life"])
	if main.current_left <= 0.0:
		return
	gust_cd -= delta
	if gust_cd > 0.0:
		return
	gust_cd = randf_range(0.25, 0.45)
	# sopros passam pela ilha, vindos do lado da corrente
	var d: Vector2 = main.current_dir
	var r: float = (main.island.radius_cells() + 2.5) * G.TILE
	var pos: Vector2 = main.island.position - d * (r + 160.0) + d.orthogonal() * randf_range(-r, r)
	gusts.append({"pos": pos, "t": 0.0, "life": 1.6, "size": randf_range(150.0, 220.0)})


# ---------- pulo ----------

func jump_fx(from: Vector2, to: Vector2) -> void:
	jumps.append({"from": from, "to": to, "t": 0.0})


func _jump_point(j: Dictionary, k: float) -> Vector2:
	var h: float = 90.0 + j["from"].distance_to(j["to"]) * 0.35
	return j["from"].lerp(j["to"], k) + Vector2(0, -sin(k * PI) * h)


# ---------- desenho ----------

func _draw() -> void:
	var night: float = main.night
	# sombras das nuvens (somem à noite: sem sol não tem sombra)
	var ca: float = (0.24 + main.rain * 0.1) * (1.0 - night * 0.85)
	if ca > 0.01:
		var sz := cloud_tex.get_size()
		for c in clouds:
			draw_set_transform(c["pos"], c["rot"], Vector2.ONE * c["size"])
			draw_texture_rect(cloud_tex, Rect2(-sz * 0.5, sz), false, Color(0.02, 0.08, 0.16, ca))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	_draw_gusts()
	_draw_jump_targets()
	for j in jumps:
		_draw_jump(j)
	for b in bolts:
		var a: float = 1.0 - b["t"] / 0.4
		var flick: float = 0.6 + 0.4 * sin(b["t"] * 90.0)
		draw_polyline(b["pts"], Color(0.75, 0.85, 1.0, 0.45 * a), 26, true)
		draw_polyline(b["pts"], Color(1, 1, 0.9, a * flick), 8, true)
		draw_polyline(b["pts"], Color(1, 1, 1, a), 3, true)
		draw_polyline(b["branch"], Color(1, 1, 0.85, a * flick * 0.8), 4, true)
		draw_circle(b["at"], 30 * a + 8, Color(1, 1, 0.8, 0.35 * a))


func _draw_gusts() -> void:
	var tx := G.tex("sombra_sopro")
	var d: Vector2 = main.current_dir
	if d == Vector2.ZERO:
		return
	var ang := d.angle()
	# aviso: o sopro aparece do lado de onde a corrente vai vir, pulsando
	if main.current_warn > 0.0:
		var r: float = (main.island.radius_cells() + 2.0) * G.TILE
		var p: Vector2 = main.island.position - d * (r + 60.0)
		var pulse := 1.0 + sin(t * 10.0) * 0.08
		_draw_sopro(tx, p, ang, 200.0 * pulse, 0.85)
	for g in gusts:
		var k: float = g["t"] / g["life"]
		var a: float = sin(k * PI) * 0.55
		_draw_sopro(tx, g["pos"], ang, g["size"], a)


func _draw_sopro(tx: Texture2D, p: Vector2, ang: float, length: float, a: float) -> void:
	if tx:
		var sz := tx.get_size()
		var k := length / sz.x
		draw_set_transform(p, ang, Vector2(k, k))
		draw_texture_rect(tx, Rect2(-sz * 0.5, sz), false, Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		var dir := Vector2.RIGHT.rotated(ang)
		for i in 3:
			var o := dir.orthogonal() * (i - 1) * 22.0
			draw_line(p + o - dir * length * 0.4, p + o + dir * length * 0.4, Color(1, 1, 1, a), 6, true)


func _draw_jump_targets() -> void:
	if not main.jump_choice:
		return
	var from: Vector2 = main.island.cell_to_world(main.island.tobe.cpos)
	for inc in main.jump_targets:
		if not is_instance_valid(inc):
			continue
		var c: Vector2 = inc.position
		# anel de bolinhas brancas girando em volta da ilha
		for i in 10:
			var ang := t * 2.5 + i * TAU / 10.0
			var r := G.TILE * 0.85 + sin(t * 6.0 + i) * 3.0
			draw_circle(c + Vector2(cos(ang), sin(ang)) * r, 6.0, Color(1, 1, 1, 0.95))
		# trilha de bolinhas do Tobé até lá
		var h: float = 60.0 + from.distance_to(c) * 0.25
		for i in range(1, 9):
			var k := fmod(float(i) / 9.0 + t * 0.5, 1.0)
			var p := from.lerp(c, k) + Vector2(0, -sin(k * PI) * h)
			draw_circle(p, 3.5, Color(1, 1, 1, 0.6))


func _draw_jump(j: Dictionary) -> void:
	var k: float = j["t"] / JUMP_DUR
	var p := _jump_point(j, k)
	for i in 5:
		var kk: float = max(0.0, k - i * 0.04)
		draw_circle(_jump_point(j, kk), 5.0 - i * 0.8, Color(1, 1, 1, 0.5 - i * 0.08))
	var tx := G.tex("tobe")
	var spin := sin(k * PI) * 0.4
	draw_set_transform(p, spin, Vector2.ONE * (1.0 + sin(k * PI) * 0.25))
	if tx:
		var sz := tx.get_size()
		var s := G.TILE * 0.95 / sz.y
		draw_texture_rect(tx, Rect2(-sz * s * 0.5, sz * s), false)
	else:
		G.outlined_circle(self, Vector2.ZERO, 22, Color("9bd27a"), Color("3f7f2c"), 6)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
