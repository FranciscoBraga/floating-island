extends Node2D
## Desafios do mar (um de cada vez, como os outros eventos):
## - Tartaruga das profundezas: sobe de repente com um presente nas costas. Leve a ilha até ela
##   (uma setinha na borda da tela mostra onde está) e o Tobé ganha uma roupa nova.
## - Peixes-voadores: saltam só na vertical, em filas avisadas por linhas tracejadas. A cada 5 batidas
##   na ilha, uma peça quebra. Desviou de todos: prêmio.
## - Sereia: passa sentada numa ilhota que gira devagar, segurando uma concha de uma cor. Encoste na
##   ilhota quando o lado daquela cor estiver virado para a sua ilha: ganha um item ou +50% num poder.

var main: Node
var t := 0.0
var turtle := {}     # {"pos", "state" (rise·wait·happy·dive), "st", "left"}
var mermaid := {}    # {"pos", "vel", "rot", "edges", "want", "state" (swim·bye·dive), "st", "t"}
var fish: Array = [] # {"pos", "vel", "state" (warn·fly·hit), "st", "x", "dir"}
var fish_queue: Array = []  # {"at", "dx", "dir"}: peixes que ainda vão saltar nesta onda
var fish_wave := false
var wave_t := 0.0
var fish_hits := 0          # batidas desde a última peça quebrada
var fish_any_hit := false
var turtle_t := G.TURTLE_FIRST
var fly_t := G.FLYFISH_FIRST
var mermaid_t := G.MERMAID_FIRST
var vortex := {}     # {"pos", "t", "state" (spin·caught·fade), "st"}
var vortex_t := G.VORTEX_FIRST
var lock := 0.0      # > 0: a ilha está presa no redemoinho (sem controle)
var stars: Array = []  # estrelas-do-mar boiando: {"pos", "t", "rot"}
var star_t := 30.0


func reset() -> void:
	turtle = {}
	mermaid = {}
	fish.clear()
	fish_queue.clear()
	fish_wave = false
	fish_hits = 0
	turtle_t = G.TURTLE_FIRST
	fly_t = G.FLYFISH_FIRST
	mermaid_t = G.MERMAID_FIRST
	vortex = {}
	vortex_t = G.VORTEX_FIRST
	lock = 0.0
	stars.clear()
	star_t = randf_range(25.0, 40.0)


func busy() -> bool:
	return not turtle.is_empty() or not mermaid.is_empty() or fish_wave or not vortex.is_empty()


func update(delta: float) -> void:
	t += delta
	if not main._event_busy():
		turtle_t -= delta
		if main.world_idx >= G.FLYFISH_FROM_WORLD:
			fly_t -= delta
		if main.world_idx >= G.MERMAID_FROM_WORLD:
			mermaid_t -= delta
		if main.world_idx >= G.VORTEX_FROM_WORLD:
			vortex_t -= delta
		if turtle_t <= 0.0:
			turtle_t = randf_range(G.TURTLE_EVERY[0], G.TURTLE_EVERY[1])
			spawn_turtle()
		elif fly_t <= 0.0:
			fly_t = randf_range(G.FLYFISH_EVERY[0], G.FLYFISH_EVERY[1])
			launch_fish()
		elif mermaid_t <= 0.0:
			mermaid_t = randf_range(G.MERMAID_EVERY[0], G.MERMAID_EVERY[1])
			spawn_mermaid()
		elif vortex_t <= 0.0:
			vortex_t = randf_range(G.VORTEX_EVERY[0], G.VORTEX_EVERY[1])
			spawn_vortex()
	_update_stars(delta)
	_update_vortex(delta)
	_update_turtle(delta)
	if main.state != "play":
		return
	_update_mermaid(delta)
	_update_fish(delta)


var under: Node2D   # camada embaixo da ilha (água do redemoinho)


func _process(_delta: float) -> void:
	queue_redraw()
	if under:
		under.queue_redraw()


## O que a HUD mostra na borda da tela quando está fora dela.
func markers() -> Array:
	var out: Array = []
	if turtle.get("state", "") in ["rise", "wait"]:
		out.append({"pos": turtle["pos"], "kind": "tartaruga"})
	if mermaid.get("state", "") == "swim":
		out.append({"pos": mermaid["pos"], "kind": "sereia", "elem": mermaid["want"]})
	return out


# ---------- redemoinho (desafio) ----------

## Nasce do lado da ilha (a ilha anda para os lados, então dá para fugir andando).
func spawn_vortex(at := Vector2.INF) -> void:
	var pos := at
	if pos == Vector2.INF:
		var side := -1.0 if randf() < 0.5 else 1.0
		pos = main.island.position + Vector2(side * (main.island.radius_cells() + 3.0) * G.TILE, randf_range(-0.6, 0.6) * G.TILE)
	vortex = {"pos": pos, "t": 0.0, "state": "spin", "st": 0.0}
	main.hud.banner("Redemoinho!", "Ande para longe: se a ilha chegar no meio, ela gira sem controle")
	main.sfx.play("whoosh", 0.5)


func _update_vortex(delta: float) -> void:
	if vortex.is_empty():
		return
	vortex["t"] += delta
	vortex["st"] += delta
	var isl = main.island
	match vortex["state"]:
		"spin":
			var to: Vector2 = vortex["pos"] - isl.position
			var d := to.length()
			var reach := G.VORTEX_RANGE * G.TILE
			if d < G.VORTEX_CATCH * G.TILE:
				_vortex_catch()
			elif d < reach:
				# puxa mais forte perto do centro
				var k := 1.0 - d / reach
				isl.position += to / d * G.VORTEX_PULL * (0.25 + 0.75 * k) * delta
			if vortex["state"] == "spin" and vortex["t"] >= G.VORTEX_LIFE:
				vortex["state"] = "fade"
				vortex["st"] = 0.0
				main.vortex_escaped()
		"caught":
			lock -= delta
			isl.position = isl.position.lerp(vortex["pos"], 1.0 - exp(-delta * 4.0))
			if lock <= 0.0:
				lock = 0.0
				main.vortex_release()
				vortex["state"] = "fade"
				vortex["st"] = 0.0
		"fade":
			if vortex["st"] >= 1.2:
				vortex = {}


func _vortex_catch() -> void:
	vortex["state"] = "caught"
	vortex["st"] = 0.0
	lock = G.VORTEX_LOCK
	main.vortex_caught()


# ---------- estrela-do-mar boiando ----------

func spawn_star(at := Vector2.INF) -> void:
	var pos := at
	if pos == Vector2.INF:
		var r: float = (main.island.radius_cells() + randf_range(2.5, 4.5)) * G.TILE
		pos = main.island.position + Vector2.from_angle(randf() * TAU) * r
	stars.append({"pos": pos, "t": 0.0, "rot": randf() * TAU})


func _update_stars(delta: float) -> void:
	star_t -= delta
	if star_t <= 0.0:
		star_t = randf_range(G.FLOAT_STAR_EVERY[0], G.FLOAT_STAR_EVERY[1])
		spawn_star()
	for st in stars:
		st["t"] += delta
		st["pos"] += Vector2(sin(st["t"] * 0.6), cos(st["t"] * 0.45)) * 8.0 * delta
		if not main._edge_hit(st["pos"], 0.95).is_empty():
			st["t"] = 999.0
			main.give_star(st["pos"], "")
			main.splash(st["pos"])
	stars = stars.filter(func(st): return st["t"] < G.FLOAT_STAR_LIFE)


# ---------- tartaruga ----------

func spawn_turtle(at := Vector2.INF) -> void:
	var pos := at
	if pos == Vector2.INF:
		var r: float = (main.island.radius_cells() + randf_range(4.5, 6.5)) * G.TILE
		pos = main.island.position + Vector2.from_angle(randf() * TAU) * r
	turtle = {"pos": pos, "state": "rise", "st": 0.0, "left": G.TURTLE_TIME}
	main.hud.banner("A tartaruga subiu!", "Leve a ilha até ela para ganhar o presente")
	main.sfx.play("wave", 0.7)


func _turtle_set(s: String) -> void:
	turtle["state"] = s
	turtle["st"] = 0.0


func _update_turtle(delta: float) -> void:
	if turtle.is_empty():
		return
	turtle["st"] += delta
	match turtle["state"]:
		"rise":
			if turtle["st"] >= 1.6:
				_turtle_set("wait")
				main.splash(turtle["pos"])
		"wait":
			turtle["left"] -= delta
			turtle["pos"] += Vector2(sin(t * 0.7), cos(t * 0.5)) * 6.0 * delta
			if not main._edge_hit(turtle["pos"], 1.05).is_empty():
				_turtle_set("happy")
				main.turtle_gift(turtle["pos"])
			elif turtle["left"] <= 0.0:
				_turtle_set("dive")
				main.popup(turtle["pos"] + Vector2(0, -70), "A tartaruga voltou para o fundo", Color("d6f5c8"))
		"happy":
			if turtle["st"] >= 1.4:
				_turtle_set("dive")
		"dive":
			if turtle["st"] >= 1.5:
				turtle = {}


# ---------- sereia ----------

func spawn_mermaid() -> void:
	var edges := [0, 1, 2, 3]
	edges.shuffle()
	var pos: Vector2 = main._screen_edge_point(randi() % 4, randf_range(-0.25, 0.25), G.TILE * 1.5)
	var dir_in: Vector2 = (main.island.position - pos).normalized()
	var aim: Vector2 = main.island.position + dir_in.orthogonal() * (1.0 if randf() < 0.5 else -1.0) * (main.island.radius_cells() + 0.6) * G.TILE
	mermaid = {"pos": pos, "vel": (aim - pos).normalized() * 55.0, "rot": randf() * TAU, "edges": edges,
		"want": randi() % 4, "state": "swim", "st": 0.0, "t": 0.0}
	main.hud.banner("A sereia chegou!", "Encoste quando o lado da cor da concha dela estiver virado para você")
	main.sfx.play("gold", 0.6)


## Cor do lado da ilhota da sereia virado para um ponto do mundo.
func mermaid_side(target: Vector2) -> int:
	var v: Vector2 = (target - mermaid["pos"]).rotated(-mermaid["rot"])
	return mermaid["edges"][G.dir_from_vec(v)]


func _update_mermaid(delta: float) -> void:
	if mermaid.is_empty():
		return
	mermaid["t"] += delta
	mermaid["st"] += delta
	mermaid["pos"] += mermaid["vel"] * delta
	match mermaid["state"]:
		"swim":
			mermaid["rot"] += G.MERMAID_SPIN * delta
			var hit: Dictionary = main._edge_hit(mermaid["pos"], 1.1)
			if not hit.is_empty():
				var cw: Vector2 = main.island.cell_to_world(Vector2(hit["cell"]))
				var side := mermaid_side(cw)
				var away: Vector2 = (mermaid["pos"] - cw).normalized()
				if side == mermaid["want"]:
					mermaid["state"] = "bye"
					mermaid["vel"] = away * 90.0
					main.mermaid_reward(mermaid["pos"], mermaid["want"])
				else:
					mermaid["state"] = "dive"
					mermaid["vel"] = away * 30.0
					main.popup(mermaid["pos"] + Vector2(0, -80), "Não era essa cor! A sereia mergulhou", Color("ffd6f0"))
					main.sfx.play("whoosh", 0.8)
				mermaid["st"] = 0.0
				return
			var view: Rect2 = main._view_world()
			var rel: Vector2 = mermaid["pos"] - view.get_center()
			if mermaid["t"] > 6.0 and rel.length() > view.size.length() * 0.85 and mermaid["vel"].dot(rel) > 0.0:
				mermaid = {}
		"bye":
			if mermaid["st"] > 2.5:
				mermaid = {}
		"dive":
			if mermaid["st"] > 1.3:
				mermaid = {}


# ---------- peixes-voadores ----------

## Uma onda: os peixes saltam um a um, em filas verticais perto de onde a ilha está.
func launch_fish() -> void:
	fish_queue.clear()
	var at := 0.0
	for i in G.FLYFISH_COUNT:
		at += randf_range(0.55, 0.95)
		fish_queue.append({"at": at, "dx": randf_range(-1.6, 1.6), "dir": 1.0 if randf() < 0.5 else -1.0})
	fish_wave = true
	wave_t = 0.0
	fish_hits = 0
	fish_any_hit = false
	main.hud.banner("Peixes-voadores!", "Saia das linhas: 5 batidas quebram uma peça")
	main.sfx.play("whoosh", 1.2)


func _update_fish(delta: float) -> void:
	if not fish_wave:
		return
	wave_t += delta
	var view: Rect2 = main._view_world()
	while not fish_queue.is_empty() and fish_queue[0]["at"] <= wave_t:
		var q: Dictionary = fish_queue.pop_front()
		# mira onde a ilha está agora (por isso dá para desviar andando para o lado)
		var x: float = main.island.position.x + q["dx"] * G.TILE
		fish.append({"x": x, "dir": q["dir"], "state": "warn", "st": 0.0, "pos": Vector2(x, 0), "vel": Vector2.ZERO, "hit": false})
	for f in fish:
		f["st"] += delta
		match f["state"]:
			"warn":
				if f["st"] >= G.FLYFISH_WARN:
					f["state"] = "fly"
					f["st"] = 0.0
					var y0: float = view.position.y - 40.0 if f["dir"] > 0.0 else view.end.y + 40.0
					f["pos"] = Vector2(f["x"], y0)
					f["vel"] = Vector2(0, f["dir"] * G.FLYFISH_SPEED)
					main.sfx.play("whoosh", 1.7, -8.0)
			"fly":
				f["pos"] += f["vel"] * delta
				var hit: Dictionary = main._edge_hit(f["pos"], 0.62)
				if not hit.is_empty():
					_fish_hit(f, hit["cell"])
			"hit":
				f["pos"] += f["vel"] * delta
				f["vel"] = f["vel"].lerp(Vector2.ZERO, delta * 1.5)
	fish = fish.filter(func(f): return f["state"] == "warn" or (f["state"] == "hit" and f["st"] < 0.8) \
		or (f["state"] == "fly" and view.grow(120.0).has_point(f["pos"])))
	if fish_queue.is_empty() and fish.is_empty():
		fish_wave = false
		if not fish_any_hit:
			main.flyfish_prize()


func _fish_hit(f: Dictionary, cell: Vector2i) -> void:
	f["state"] = "hit"
	f["st"] = 0.0
	f["vel"] = Vector2(randf_range(-1, 1) * 200.0, -f["vel"].y * 0.35)
	var wp: Vector2 = main.island.cell_to_world(Vector2(cell))
	if main.island.bubble:
		main.pop_bubble(wp)
		return
	fish_hits += 1
	fish_any_hit = true
	main.shake = 6.0
	main.sfx.play("bump", 1.3)
	main.burst(wp, Color(0.8, 0.95, 1.0), 10, 200.0, 0.4)
	if fish_hits < G.FLYFISH_BREAK:
		main.popup(wp + Vector2(0, -30), "Batida %d/%d" % [fish_hits, G.FLYFISH_BREAK], Color("cfe8ff"))
		return
	fish_hits = 0
	main.flyfish_break(cell)


# ---------- desenho ----------

func _draw() -> void:
	if main == null:
		return
	for st in stars:
		var a: float = clamp((G.FLOAT_STAR_LIFE - st["t"]) / 2.0, 0.0, 1.0)
		var p: Vector2 = st["pos"]
		draw_circle(p, 30 + sin(t * 3.0 + st["rot"]) * 3.0, Color(1, 1, 1, 0.2 * a))
		draw_arc(p, 34 + sin(t * 2.0) * 4.0, 0, TAU, 24, Color(1, 0.85, 0.6, 0.5 * a), 3, true)
		G.draw_power(self, "estrela", p + Vector2(0, sin(t * 2.0 + st["rot"]) * 3.0), 20)
	_draw_fish_warnings()
	if not turtle.is_empty():
		_draw_turtle()
	if not mermaid.is_empty():
		_draw_mermaid()
	for f in fish:
		if f["state"] != "warn":
			_draw_flyfish(f)


## Desenhado numa camada embaixo da ilha (é água girando).
func draw_vortex_on(ci: CanvasItem) -> void:
	if vortex.is_empty():
		return
	var p: Vector2 = vortex["pos"]
	var a := 1.0
	if vortex["state"] == "fade":
		a = clamp(1.0 - vortex["st"] / 1.2, 0.0, 1.0)
	elif vortex["t"] < 1.0:
		a = vortex["t"]
	var r := G.VORTEX_RANGE * G.TILE
	# alcance: anel fraco
	ci.draw_arc(p, r, 0, TAU, 64, Color(1, 1, 1, 0.12 * a), 3, true)
	# água escura no meio e braços em espiral girando
	for i in 6:
		ci.draw_circle(p, r * (0.5 - i * 0.07), Color(0.02, 0.15, 0.3, 0.06 * a))
	var spin: float = vortex["t"] * (2.4 if vortex["state"] != "caught" else 4.0)
	for arm in 4:
		var pts := PackedVector2Array()
		for k in 28:
			var u := k / 27.0
			var ang := spin + arm * TAU / 4.0 + u * 4.2
			pts.append(p + Vector2.from_angle(ang) * (12.0 + u * r * 0.78))
		ci.draw_polyline(pts, Color(0.85, 0.97, 1.0, 0.55 * a), 5, true)
		ci.draw_polyline(pts, Color(1, 1, 1, 0.25 * a), 12, true)
	ci.draw_circle(p, 16, Color(0.02, 0.1, 0.22, 0.6 * a))
	if vortex["state"] == "caught":
		# relógio: quanto falta para soltar
		var c := p + Vector2(0, -r * 0.5)
		ci.draw_circle(c, 18, Color(0, 0, 0, 0.35))
		ci.draw_arc(c, 15, -PI / 2, -PI / 2 + TAU * clamp(lock / G.VORTEX_LOCK, 0.0, 1.0), 24, Color.WHITE, 5, true)


func _draw_turtle() -> void:
	var p: Vector2 = turtle["pos"]
	var st: float = turtle["st"]
	var s := G.TILE * 0.62
	var a := 1.0
	match turtle["state"]:
		"rise":
			# subindo das profundezas: sombra escura que cresce e clareia
			var k: float = clamp(st / 1.6, 0.0, 1.0)
			s *= 0.5 + 0.5 * k
			a = 0.3 + 0.7 * k
			for i in 6:
				var bp := p + Vector2(sin(i * 2.1 + t * 3.0) * s, -fmod(t * 60.0 + i * 25.0, 90.0))
				draw_arc(bp, 4 + i % 3, 0, TAU, 10, Color(1, 1, 1, 0.6), 2, true)
		"dive":
			var k: float = clamp(st / 1.5, 0.0, 1.0)
			s *= 1.0 - 0.5 * k
			a = 1.0 - k
	draw_circle(p, s * 1.5 + sin(t * 2.0) * 4.0, Color(1, 1, 1, 0.18 * a))
	if turtle["state"] == "wait":
		draw_arc(p, s * 1.7 + sin(t * 4.0) * 5.0, 0, TAU, 40, Color(1, 1, 0.8, 0.5), 4, true)
	G.draw_turtle(self, p, s, t, -PI / 2.0)
	if a < 0.99:
		draw_circle(p, s * 1.25, Color(0.06, 0.28, 0.42, (1.0 - a) * 0.85))
	if turtle["state"] in ["rise", "wait"]:
		G.draw_gift(self, p + Vector2(0, -s * 0.15 + sin(t * 3.0) * 3.0), s * 0.32)
	if turtle["state"] == "wait":
		var c := p + Vector2(0, -s * 1.6)
		var frac: float = clamp(turtle["left"] / G.TURTLE_TIME, 0.0, 1.0)
		draw_circle(c, 16, Color(0, 0, 0, 0.3))
		draw_arc(c, 13, -PI / 2, -PI / 2 + TAU * frac, 24, Color("ff6b6b") if turtle["left"] < 8.0 else Color.WHITE, 5, true)
	if turtle["state"] == "happy":
		var k: float = turtle["st"] / 1.4
		G.draw_gift(self, p + Vector2(0, -s * 0.2 - k * 120.0), s * 0.32 * (1.0 - k * 0.5))


func _draw_mermaid() -> void:
	var p: Vector2 = mermaid["pos"]
	var a := 1.0
	var sink := 0.0
	if mermaid["state"] == "dive":
		a = clamp(1.0 - mermaid["st"] / 1.3, 0.0, 1.0)
		sink = mermaid["st"] * 20.0
	elif mermaid["state"] == "bye":
		a = clamp(2.5 - mermaid["st"], 0.0, 1.0)
	var h := G.TILE * 0.5
	# ilhota girando com as 4 cores
	draw_set_transform(p, mermaid["rot"], Vector2.ONE * (1.0 - sink * 0.01))
	draw_circle(Vector2.ZERO, h + 22 + sin(t * 3.0) * 3.0, Color(1, 0.8, 0.95, 0.22 * a))
	G.rounded_box(self, Rect2(Vector2(-h - 6, -h - 6), Vector2(h * 2 + 12, h * 2 + 12)), Color(G.SAND_DARK, a), Color(0, 0, 0, 0), 0, 18)
	G.rounded_box(self, Rect2(Vector2(-h - 1, -h - 1), Vector2(h * 2 + 2, h * 2 + 2)), Color(G.SAND, a), Color(0, 0, 0, 0), 0, 15)
	for i in 4:
		G.draw_edge_band(self, Vector2.ZERO, G.DIRS[i], h - 2.0, mermaid["edges"][i])
	draw_set_transform(Vector2(p.x, p.y + sink), 0, Vector2.ONE)
	# sereia sentada, de frente (não gira com a ilhota)
	var skin := Color("ffd1b0")
	var tail := Color("2fc4b2")
	var tail_d := Color("137a6e")
	var wag := sin(t * 2.5) * 6.0
	G.outlined_poly(self, PackedVector2Array([Vector2(-12, 0), Vector2(12, 0), Vector2(16, 14), Vector2(6 + wag, 30), Vector2(-4 + wag, 30), Vector2(-14, 14)]), tail, tail_d, 3)
	G.outlined_poly(self, PackedVector2Array([Vector2(1 + wag, 28), Vector2(18 + wag, 40), Vector2(1 + wag, 36), Vector2(-16 + wag, 40)]), tail, tail_d, 3)
	draw_line(Vector2(-8, 8), Vector2(8, 8), tail_d, 2)
	draw_line(Vector2(-6, 16), Vector2(6, 16), tail_d, 2)
	G.outlined_poly(self, PackedVector2Array([Vector2(-10, 1), Vector2(10, 1), Vector2(8, -18), Vector2(-8, -18)]), skin, Color("b4795a"), 3)
	draw_circle(Vector2(-4, -12), 3.5, Color("ff8fb8"))
	draw_circle(Vector2(4, -12), 3.5, Color("ff8fb8"))
	# cabelo, rosto e olhos
	G.outlined_circle(self, Vector2(0, -30), 15, Color("c2306b"), Color("6e1239"), 3)
	G.outlined_circle(self, Vector2(0, -28), 11, skin, Color("b4795a"), 2)
	draw_circle(Vector2(-4, -29), 2, Color("1d2b4a"))
	draw_circle(Vector2(4, -29), 2, Color("1d2b4a"))
	draw_arc(Vector2(0, -25), 3.5, 0.3, PI - 0.3, 8, Color("b4495a"), 1.5, true)
	draw_line(Vector2(-15, -32), Vector2(-17, -10), Color("c2306b"), 6)
	draw_line(Vector2(15, -32), Vector2(17, -10), Color("c2306b"), 6)
	# braço levantando a concha com a cor que ela quer
	var want: int = mermaid["want"]
	var wave := sin(t * 8.0) * 0.4 if mermaid["state"] == "bye" else 0.0
	var hand := Vector2(22, -40).rotated(wave)
	draw_line(Vector2(8, -14), hand, skin.darkened(0.15), 5)
	G.outlined_circle(self, hand + Vector2(4, -16), 17 + sin(t * 4.0) * 1.5, G.ELEM[want], G.ELEM_DARK[want], 4)
	G.draw_symbol(self, want, hand + Vector2(4, -16), 9, G.ELEM[want].lightened(0.45), G.ELEM_DARK[want], 2)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _draw_fish_warnings() -> void:
	if fish.is_empty():
		return
	var view: Rect2 = main._view_world()
	for f in fish:
		if f["state"] != "warn":
			continue
		var blink := 0.55 + 0.45 * sin(t * 14.0)
		var x: float = f["x"]
		draw_dashed_line(Vector2(x, view.position.y), Vector2(x, view.end.y), Color(1, 1, 1, 0.55 * blink), 5, 24, true)
		# setinha na borda de onde ele vai sair
		var y: float = view.position.y + 70.0 if f["dir"] > 0.0 else view.end.y - 210.0
		var d := Vector2(0, f["dir"])
		var c := Vector2(x, y)
		G.outlined_poly(self, PackedVector2Array([c + d * 26, c - d * 8 + Vector2(18, 0), c - d * 8 - Vector2(18, 0)]), Color(0.8, 0.95, 1.0, blink), Color("17788f"), 3)


func _draw_flyfish(f: Dictionary) -> void:
	var p: Vector2 = f["pos"]
	var ang: float = f["vel"].angle() if f["vel"].length() > 1.0 else PI / 2.0
	var spin: float = f["st"] * 12.0 if f["state"] == "hit" else 0.0
	var a: float = 1.0 if f["state"] == "fly" else clamp(1.0 - f["st"] / 0.8, 0.0, 1.0)
	# sombra na água (ele está no ar)
	draw_set_transform(p + Vector2(26, 34), ang, Vector2(1, 0.5))
	draw_circle(Vector2.ZERO, 16, Color(0, 0, 0, 0.18 * a))
	draw_set_transform(p, ang + spin, Vector2.ONE)
	var flap := 0.6 + 0.4 * sin(t * 30.0)
	var body := Color(0.55, 0.75, 0.95, a)
	var dark := Color(0.1, 0.25, 0.45, a)
	for s in [-1.0, 1.0]:
		G.outlined_poly(self, PackedVector2Array([Vector2(8, 0), Vector2(-14, s * 34 * flap), Vector2(-2, s * 6)]), Color(0.85, 0.93, 1.0, a * 0.9), dark, 2)
	var pts := PackedVector2Array()
	for i in 16:
		var aa := TAU * i / 16.0
		pts.append(Vector2(cos(aa) * 24, sin(aa) * 8 * (1.0 - 0.4 * maxf(0.0, -cos(aa)))))
	G.outlined_poly(self, pts, body, dark, 3)
	G.outlined_poly(self, PackedVector2Array([Vector2(-20, 0), Vector2(-34, -10), Vector2(-30, 0), Vector2(-34, 10)]), body, dark, 2)
	draw_circle(Vector2(14, -3), 2.5, Color(0.1, 0.1, 0.2, a))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if f["state"] == "fly":
		for i in 4:
			draw_circle(p - f["vel"].normalized() * (30 + i * 14), 4 - i * 0.8, Color(1, 1, 1, 0.5 - i * 0.1))
