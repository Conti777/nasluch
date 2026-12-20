extends RefCounted
## Przekroj stacji: pomieszczenia, operator, awarie i "obecnosc".
## Nie wie nic o radiu - main.gd pyta go o stan i reaguje na sygnaly.

signal message(text: String)
signal penalty                 # obecnosc dotarla do pokoju radiowego
signal thud                    # gluchy odglos (cos sie stalo w stacji)
signal action_done(id: String)
signal encounter               # operator wszedl do pomieszczenia, w ktorym cos jest

const R_ROOF := 0
const R_BED := 1
const R_RADIO := 2
const R_STORE := 3
const R_HALL := 4
const R_BASE := 5
const R_K7 := 6               # rozdzial III: pokoj, ktorego wczesniej nie bylo

const NAMES: Array[String] = ["DACH", "SYPIALNIA", "RADIO", "MAGAZYN", "KORYTARZ", "PIWNICA", "K-7"]
# wspolrzedne lokalne przekroju (600 x 510)
const SIZE := Vector2(600, 510)
const RECTS: Array[Rect2] = [
	Rect2(100, 0, 400, 90),
	Rect2(0, 90, 300, 140),
	Rect2(300, 90, 300, 140),
	Rect2(0, 230, 300, 140),
	Rect2(300, 230, 300, 140),
	Rect2(100, 370, 300, 140),
	Rect2(400, 370, 200, 140),
]
# ktore pomieszczenia sa polaczone (drabina, schody, drzwi)
const ADJ: Array[Array] = [[2], [2], [0, 1, 4], [4], [2, 3, 5], [4, 6], [5]]

# --- Strojenie balansu ---

const C_HOT := Color(1.0, 0.75, 0.25)
const C_ODD := Color(0.75, 0.55, 1.0)

# ustawiane przez main.gd na poczatku nocy (zaleza od ulepszen)
var move_time := 1.3          # sekundy na przejscie do sasiedniego pomieszczenia
var pres_step := 13.0         # co ile sekund obecnosc przesuwa sie o jedno pomieszczenie

# stan trwaly (zapisywany przez main.gd)
var flags: Dictionary = {}

# ustawiane przez main.gd co klatke
var frags := 0
var night_no := 0
var can_listen := true
var at_console := false

# stan nocy
var visited: Array[bool] = []
var op_room := R_RADIO
var op_path: Array[int] = []
var op_t := 0.0
var power := true
var antenna_ok := true
var pres_room := -1
var pres_t := 0.0
var enc_active := false       # trwa spotkanie: obecnosc stoi w miejscu
var schedule: Array[Dictionary] = []
var night_t := 0.0
var night_len := 120.0
var act_id := ""
var act_left := 0.0
var act_total := 1.0
var flicker := 0.0
var font_k := 1.0

# straszaki: rzeczy, ktore monitor pokazuje, choc ich nie ma (ustawia main.gd)
var fake_room := -1           # falszywy alarm: pomieszczenie swieci jak przy obecnosci
var ghost_dot := false        # drugi znacznik obok operatora na miniaturze
var label_room := -1          # podpis pomieszczenia na chwile zmienia tresc
var label_text := ""

# rozdzial III (ustawia main.gd)
var k7_open := false          # pokoj K-7 istnieje
var final_night := false      # ostatnia noc: zmiennik idzie do stacji
var relief_room := -1         # gdzie stoi zmiennik (-1 = jeszcze go nie ma)
var relief_door := false      # true = stoi za drzwiami korytarza, jeszcze na zewnatrz


func _init() -> void:
	visited.resize(RECTS.size())
	visited.fill(false)
	visited[R_RADIO] = true


func start_night(night: int, length: float) -> void:
	night_no = night
	night_len = length
	night_t = 0.0
	op_room = R_RADIO
	op_path.clear()
	op_t = 0.0
	power = true
	antenna_ok = true
	pres_room = -1
	enc_active = false
	fake_room = -1
	ghost_dot = false
	label_room = -1
	act_id = ""
	visited[R_RADIO] = true

	schedule.clear()
	# pierwsze noce sa wyrezyserowane: jedna nowa rzecz na noc
	match night:
		1:
			pass                                     # tylko radio
		2:
			schedule.append({"t": length * 0.3, "kind": "gen"})
		3:
			schedule.append({"t": length * 0.35, "kind": "pres_first"})
		4:
			schedule.append({"t": length * 0.3, "kind": "ant"})
			schedule.append({"t": length * randf_range(0.5, 0.8), "kind": "pres"})
		_:
			if not final_night and randf() < 0.6:
				schedule.append({"t": length * randf_range(0.2, 0.7), "kind": "gen"})
			if not final_night and randf() < 0.5:
				schedule.append({"t": length * randf_range(0.15, 0.8), "kind": "ant"})
			@warning_ignore("integer_division")
			var visits := mini(1 + frags / 6, 3)
			if final_night:
				visits = 0   # ostatnia noc: tylko cisza i zmiennik
			for i in visits:
				schedule.append({"t": length * randf_range(0.12, 0.85), "kind": "pres"})
	schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))


func is_moving() -> bool:
	return not op_path.is_empty()


func path(a: int, b: int) -> Array[int]:
	var out: Array[int] = []
	if a == b:
		return out
	var prev := {a: -1}
	var q: Array[int] = [a]
	while not q.is_empty():
		var cur: int = q.pop_front()
		if cur == b:
			break
		for n: int in ADJ[cur]:
			if not prev.has(n):
				prev[n] = cur
				q.append(n)
	var c := b
	while c != a:
		out.push_front(c)
		c = int(prev[c])
	return out


func go_to(room: int) -> void:
	act_id = ""
	if op_path.is_empty():
		op_path = path(op_room, room)
		op_t = 0.0
	else:
		var nxt := op_path[0]
		var rest := path(nxt, room)
		op_path.clear()
		op_path.append(nxt)
		op_path.append_array(rest)


func room_at(local: Vector2) -> int:
	for i in RECTS.size():
		if i == R_K7 and not k7_open:
			continue
		if RECTS[i].has_point(local):
			return i
	return -1


func actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_moving():
		return out
	match op_room:
		R_RADIO:
			var lab := "Usiądź do konsoli [E]"
			var ok := true
			if final_night:
				lab = "Na wszystkich pasmach cisza"
				ok = false
			elif not power:
				lab = "Konsola: brak zasilania"
				ok = false
			elif not can_listen:
				lab = "Dekoder odpoczywa do rana"
				ok = false
			out.append({"id": "console", "label": lab, "time": 0.0, "on": ok})
			if frags >= 3 and not flags.has("drawer"):
				out.append({"id": "drawer", "label": "Zajrzyj do szuflady", "time": 3.0, "on": true})
			if final_night and relief_room >= 0:
				out.append({"id": "end_light", "label": "Zostaw światło dla zmiennika", "time": 2.0, "on": true})
		R_K7:
			var n := int(flags.get("tape_n", 0))
			if n < 6:
				var done_today := int(flags.get("tape_night", -1)) == night_no
				out.append({"id": "tape", "label": ("Na dziś wystarczy taśm" if done_today else "Odsłuchaj taśmę %d" % (n + 1)), "time": 4.0, "on": not done_today})
			else:
				out.append({"id": "none", "label": "Wszystkie taśmy odsłuchane", "time": 0.0, "on": false})
		R_BASE:
			if not power:
				out.append({"id": "gen", "label": "Uruchom generator", "time": 3.5, "on": true})
		R_ROOF:
			if not antenna_ok:
				out.append({"id": "ant", "label": "Napraw antenę", "time": 3.5, "on": true})
			if frags >= 13 and not flags.has("count"):
				out.append({"id": "count", "label": "Policz anteny", "time": 2.0, "on": true})
			if final_night and relief_room >= 0:
				out.append({"id": "end_destroy", "label": "Zniszcz nadajnik", "time": 4.0, "on": true})
		R_BED:
			out.append({"id": "sleep", "label": "Połóż się spać (koniec nocy)", "time": 0.0, "on": true})
			if frags >= 6 and not flags.has("window"):
				out.append({"id": "window", "label": "Wyjrzyj przez okno", "time": 2.0, "on": true})
		R_STORE:
			if night_no >= 2 and not flags.has("shelves"):
				out.append({"id": "shelves", "label": "Przeszukaj regały", "time": 4.0, "on": true})
	return out


func start_action(id: String) -> void:
	for a in actions():
		if String(a["id"]) == id and bool(a["on"]):
			act_id = id
			act_total = maxf(float(a["time"]), 0.01)
			act_left = act_total
			return


func spawn_presence(room: int) -> void:
	if pres_room >= 0:
		return
	if room < 0:
		var pool: Array[int] = []
		var rooms: Array[int] = [R_STORE, R_BASE, R_BASE, R_HALL, R_BED]
		if k7_open:
			rooms.append_array([R_K7, R_K7])
		for r: int in rooms:
			if r != op_room and (op_path.is_empty() or r != op_path[-1]):
				pool.append(r)
		if pool.is_empty():
			return
		room = pool.pick_random()
	pres_room = room
	pres_t = pres_step
	thud.emit()
	message.emit("... hałas gdzieś w stacji ...")


func update(delta: float) -> void:
	night_t += delta
	flicker += delta

	# ruch operatora albo trwajaca czynnosc
	if not op_path.is_empty():
		op_t += delta / move_time
		if op_t >= 1.0:
			op_t = 0.0
			op_room = op_path.pop_front()
			visited[op_room] = true
	elif act_id != "":
		act_left -= delta
		if act_left <= 0.0:
			var id := act_id
			act_id = ""
			_finish(id)

	# zaplanowane zdarzenia nocy
	while not schedule.is_empty() and night_t >= float(schedule[0]["t"]):
		var e: Dictionary = schedule.pop_front()
		_fire(String(e["kind"]))

	# obecnosc
	if pres_room >= 0:
		var here := op_path.is_empty() and op_room == pres_room and not at_console
		if here:
			if not enc_active:
				enc_active = true
				act_id = ""
				encounter.emit()
		else:
			enc_active = false
			pres_t -= delta
			if pres_t <= 0.0:
				pres_t = pres_step
				var p := path(pres_room, R_RADIO)
				if not p.is_empty():
					pres_room = p[0]
				thud.emit()
				if pres_room == R_RADIO:
					var standing := op_path.is_empty() and op_room == R_RADIO and not at_console
					if not standing:
						# nikt jej nie zatrzymal: siada do konsoli
						pres_room = -1
						penalty.emit()
	else:
		enc_active = false


func resolve_presence(success: bool) -> void:
	enc_active = false
	if success:
		pres_room = -1
		return
	# nieudane spotkanie: przechodzi przez operatora, kradnie 20 minut nocy i idzie dalej
	night_t += night_len * 20.0 / 480.0
	var pool: Array[int] = []
	for r in RECTS.size():
		if r != op_room and r != R_RADIO and r != R_ROOF and (r != R_K7 or k7_open):
			pool.append(r)
	pres_room = pool.pick_random()
	pres_t = pres_step
	thud.emit()


func _fire(kind: String) -> void:
	match kind:
		"gen":
			if power:
				power = false
				thud.emit()
				message.emit("Generator zgasł. W stacji ciemno.")
		"ant":
			if antenna_ok:
				antenna_ok = false
				message.emit("Sygnał siadł. Coś jest nie tak z anteną na dachu.")
		"pres":
			spawn_presence(-1)
		"pres_first":
			# pierwsza wizyta zawsze zaczyna sie daleko od radia
			spawn_presence(R_STORE if op_room != R_STORE else R_BASE)


func _finish(id: String) -> void:
	match id:
		"gen":
			power = true
			message.emit("Generator ruszył.")
		"ant":
			antenna_ok = true
			message.emit("Antena naprawiona. Ktoś poluzował śruby.")
		_:
			flags[id] = true
	action_done.emit(id)


# ---------------------------------------------------------------- rysowanie

func _rnd(n: int) -> float:
	return fposmod(sin(float(n) * 12.9898) * 43758.5453, 1.0)


func _anchor(i: int) -> Vector2:
	var r := RECTS[i]
	return Vector2(r.get_center().x, r.end.y - 10.0)


func op_pos() -> Vector2:
	if op_path.is_empty():
		return _anchor(op_room)
	return _anchor(op_room).lerp(_anchor(op_path[0]), op_t)


func draw(c: CanvasItem, o: Vector2, k: float, mini: bool, font: Font, cm: Color, cd: Color) -> void:
	var ct := cd.lerp(cm, 0.5)   # kolor podpisow: jasniejszy niz ramki
	var blink := sin(flicker * 7.0) > 0.0
	for i in RECTS.size():
		if i == R_K7 and not k7_open:
			continue
		var r := Rect2(o + RECTS[i].position * k, RECTS[i].size * k)
		var seen := visited[i]

		# tlo pomieszczenia
		if i != R_ROOF:
			var fill := Color(0.012, 0.012, 0.018)
			if seen:
				fill = cd.darkened(0.62) if power else Color(0.022, 0.026, 0.032)
			c.draw_rect(r, fill)
		if pres_room == i or fake_room == i:
			var a := 0.16 + 0.08 * sin(flicker * 11.0) + 0.05 * sin(flicker * 3.7)
			if mini:
				a = 0.5 + 0.25 * sin(flicker * 11.0)   # na miniaturze musi byc widac od razu
			c.draw_rect(r, Color(C_ODD, a))
		if i != R_ROOF:
			c.draw_rect(r, cd, false, 1.0 if mini else 2.0)
		elif not mini:
			# dach nie ma scian: sama barierka, zeby bylo widac, ze da sie tam wejsc
			c.draw_rect(r, Color(cd, 0.45), false, 1.0)

		if mini:
			continue

		# zawartosc
		if seen:
			_draw_contents(c, i, r, cm, cd)
			if label_room == i:
				c.draw_string(font, r.position + Vector2(10, 22), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * font_k), C_ODD)
			else:
				c.draw_string(font, r.position + Vector2(10, 22), NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * font_k), ct)
		elif i == R_ROOF:
			c.draw_string(font, r.position + Vector2(10, 22), "DACH  ?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * font_k), ct)
		else:
			c.draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + 8.0), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(26 * font_k), Color(ct, 0.7))

		# sylwetka: widac ja tylko przez chwile
		# obecnosci nie widac wprost: monitor pokazuje tylko zaklocenie obrazu w tym pomieszczeniu
		if pres_room == i or fake_room == i:
			var tick := int(flicker * 14.0)
			var stripes := 12 if enc_active else 7
			for j in stripes:
				var h1 := _rnd(tick * 7 + j * 13)
				var h2 := _rnd(tick * 3 + j * 29 + 5)
				var h3 := _rnd(tick + j * 41 + 11)
				var sw := r.size.x * (0.15 + 0.5 * h1)
				var sx := r.position.x + (r.size.x - sw) * h2
				if enc_active:
					# podczas spotkania zaklocenie zbiera sie w slup tuz obok operatora
					sw = 18.0 + 40.0 * h1
					sx = r.get_center().x + 34.0 + 30.0 * (h2 - 0.5)
				var sy := r.position.y + 6.0 + (r.size.y - 16.0) * h3
				c.draw_rect(Rect2(sx, sy, sw, 2.0 + 5.0 * h1), Color(C_ODD, 0.18 + 0.4 * h2))

	# alarmy (widoczne takze na miniaturze)
	if not power and blink:
		var b := RECTS[R_BASE]
		c.draw_rect(Rect2(o + (b.get_center() - Vector2(14, 14)) * k, Vector2(28, 28) * k), C_HOT)
	if not antenna_ok and blink:
		var rf := RECTS[R_ROOF]
		c.draw_rect(Rect2(o + (rf.get_center() - Vector2(14, 0)) * k, Vector2(28, 28) * k), C_HOT)

	# maszt na dachu
	var roof := RECTS[R_ROOF]
	var base := o + Vector2(roof.get_center().x, roof.end.y) * k
	c.draw_line(base, base - Vector2(0, 70) * k, cd, 1.0 if mini else 3.0)
	if not mini:
		for j in 3:
			var y := base.y - 22.0 - j * 18.0
			c.draw_line(Vector2(base.x - 22.0, y), Vector2(base.x + 22.0, y), cd, 2.0)
		if flags.has("count"):
			c.draw_line(Vector2(base.x - 30.0, base.y - 8.0), Vector2(base.x + 30.0, base.y - 8.0), Color(C_ODD, 0.7), 2.0)

	# zmiennik: bialy, idzie od drzwi korytarza
	if relief_room >= 0:
		var hr := RECTS[R_HALL]
		var rp := _anchor(relief_room)
		if relief_door:
			rp = Vector2(hr.end.x - 29.0, hr.end.y - 10.0)
		var q := o + rp * k
		var wc := Color(0.92, 0.94, 1.0, 0.55 if relief_door else 0.9)
		if mini:
			c.draw_rect(Rect2(q - Vector2(3, 7), Vector2(6, 7)), wc)
		else:
			c.draw_rect(Rect2(q - Vector2(6, 32), Vector2(12, 20)), wc)
			c.draw_circle(q - Vector2(0, 40), 7.0, wc)
			c.draw_rect(Rect2(q + Vector2(-6, -12), Vector2(5, 12)), wc)
			c.draw_rect(Rect2(q + Vector2(1, -12), Vector2(5, 12)), wc)

	# operator
	var p := o + op_pos() * k
	if mini:
		c.draw_rect(Rect2(p - Vector2(3, 7), Vector2(6, 7)), C_HOT)
		if ghost_dot:
			c.draw_rect(Rect2(p + Vector2(-13, -7), Vector2(6, 7)), C_ODD)
	elif op_room == R_RADIO and op_path.is_empty():
		# siedzi przy konsoli: widac go od tylu, na tle swiecacego monitora
		var ch := _radio_chair(Rect2(o + RECTS[R_RADIO].position * k, RECTS[R_RADIO].size * k))
		var lean := 1.5 * sin(flicker * 0.8)
		var by := ch.y - 24.0
		var body := PackedVector2Array([
			Vector2(ch.x - 15.0, by), Vector2(ch.x + 15.0, by),
			Vector2(ch.x + 16.0 + lean, by - 26.0), Vector2(ch.x + 12.0 + lean, by - 33.0),
			Vector2(ch.x + 5.0 + lean, by - 36.0), Vector2(ch.x - 5.0 + lean, by - 36.0),
			Vector2(ch.x - 12.0 + lean, by - 33.0), Vector2(ch.x - 16.0 + lean, by - 26.0)])
		c.draw_colored_polygon(body, C_HOT)
		c.draw_rect(Rect2(ch.x - 3.5 + lean, by - 40.0, 7.0, 5.0), C_HOT)
		c.draw_circle(Vector2(ch.x + lean, by - 47.0), 8.0, C_HOT)
		# oparcie krzesla zaslania dol plecow
		c.draw_rect(Rect2(ch.x - 17.0, ch.y - 40.0, 34.0, 16.0), cd.darkened(0.45))
		c.draw_rect(Rect2(ch.x - 17.0, ch.y - 40.0, 34.0, 16.0), cd.lerp(cm, 0.25), false, 1.5)
	else:
		# prosta animacja chodu: tulow podskakuje, nogi sie rozchodza
		var walking := not op_path.is_empty()
		var step := sin(flicker * 16.0) if walking else 0.0
		var bob := absf(step) * 2.0
		c.draw_rect(Rect2(p - Vector2(6, 32 + bob), Vector2(12, 20)), C_HOT)
		c.draw_circle(p - Vector2(0, 40 + bob), 7.0, C_HOT)
		c.draw_rect(Rect2(p + Vector2(-6 - 3.0 * step, -12), Vector2(5, 12)), C_HOT)
		c.draw_rect(Rect2(p + Vector2(1 + 3.0 * step, -12), Vector2(5, 12)), C_HOT)


func _radio_chair(r: Rect2) -> Vector2:
	# srodek oparcia krzesla przy monitorze (wspolrzedne ekranu)
	return Vector2(r.position.x + 245.0, r.end.y - 8.0)


func _draw_radio(c: CanvasItem, r: Rect2, fl: float, cm: Color, cd: Color) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	var line := cd.lerp(cm, 0.25)
	var dark := cd.darkened(0.45)
	var tick := int(flicker * 10.0)

	# sciana: panele i listwa
	for j in 6:
		var px := x0 + 50.0 * j
		c.draw_line(Vector2(px, y0 + 30.0), Vector2(px, fl - 2.0), Color(cd, 0.25), 1.0)
	c.draw_line(Vector2(x0 + 2.0, fl - 3.0), Vector2(r.end.x - 2.0, fl - 3.0), Color(cd, 0.6), 2.0)

	# poswiata monitora na scianie i biurku
	var scr := Rect2(x0 + 214.0, fl - 94.0, 62.0, 44.0)
	if power:
		for g in 9:
			var grow := 6.0 + 7.0 * g
			c.draw_rect(scr.grow(grow), Color(cm, 0.028 - 0.0025 * g))
		c.draw_colored_polygon(PackedVector2Array([
			scr.position + Vector2(0, scr.size.y), scr.end,
			Vector2(scr.end.x + 18.0, fl - 2.0), Vector2(scr.position.x - 30.0, fl - 2.0)]), Color(cm, 0.05))

	# zegar: wskazowki ida z noca
	var cc := Vector2(x0 + 112.0, y0 + 44.0)
	c.draw_arc(cc, 10.0, 0.0, TAU, 24, line, 1.5)
	var frac := night_t / maxf(night_len, 1.0)
	var hr := deg_to_rad(-90.0 + (22.0 + 8.0 * frac) * 30.0)
	var mn := deg_to_rad(-90.0 + fmod(frac * 480.0, 60.0) * 6.0)
	c.draw_line(cc, cc + Vector2(cos(hr), sin(hr)) * 5.5, line, 1.5)
	c.draw_line(cc, cc + Vector2(cos(mn), sin(mn)) * 8.0, line, 1.0)

	# szafa z aparatura
	var rack := Rect2(x0 + 14.0, y0 + 30.0, 64.0, fl - y0 - 30.0)
	c.draw_rect(rack, dark)
	c.draw_rect(rack, line, false, 1.5)
	var mh := rack.size.y / 4.0
	for m in 4:
		var my := rack.position.y + m * mh
		c.draw_line(Vector2(rack.position.x, my), Vector2(rack.end.x, my), Color(line, 0.6), 1.0)
		if m == 1:
			# wskaznik wychylowy
			var vu := Rect2(rack.position.x + 8.0, my + 6.0, 26.0, mh - 12.0)
			c.draw_rect(vu, Color(cm, 0.25) if power else Color(0, 0, 0, 0.4))
			c.draw_rect(vu, line, false, 1.0)
			var a := deg_to_rad(-135.0 + 90.0 * (0.4 + 0.3 * sin(flicker * 3.1) * (1.0 if power else 0.0)))
			var piv := Vector2(vu.get_center().x, vu.end.y - 1.0)
			c.draw_line(piv, piv + Vector2(cos(a), sin(a)) * (vu.size.y - 2.0), line, 1.0)
		else:
			for k in 3:
				c.draw_circle(Vector2(rack.position.x + 12.0 + k * 14.0, my + mh * 0.5), 3.5, line)
		# dioda
		var on := power and (_rnd(tick + m * 17) > 0.35)
		c.draw_rect(Rect2(rack.end.x - 11.0, my + 5.0, 4.0, 4.0), Color(C_HOT if m == 2 else cm, 0.9) if on else Color(line, 0.3))

	# biurko
	var desk_y := fl - 44.0
	c.draw_rect(Rect2(x0 + 104.0, desk_y, 188.0, 5.0), line)
	c.draw_rect(Rect2(x0 + 110.0, desk_y + 5.0, 4.0, fl - desk_y - 5.0), line)
	c.draw_rect(Rect2(x0 + 282.0, desk_y + 5.0, 4.0, fl - desk_y - 5.0), line)

	# kable od szafy do odbiornika
	for k in 3:
		var a0 := Vector2(rack.end.x, rack.position.y + 18.0 + k * 12.0)
		var a1 := Vector2(x0 + 128.0 + k * 10.0, desk_y - 4.0)
		var pts := PackedVector2Array()
		for t in 13:
			var u := t / 12.0
			var mid := (a0 + a1) * 0.5 + Vector2(0, 26.0 + k * 6.0)
			pts.append(a0.lerp(mid, u).lerp(mid.lerp(a1, u), u))
		c.draw_polyline(pts, Color(line, 0.7), 1.5)

	# odbiornik z okienkiem skali
	var rcv := Rect2(x0 + 120.0, desk_y - 26.0, 84.0, 26.0)
	c.draw_rect(rcv, dark)
	c.draw_rect(rcv, line, false, 1.5)
	var dial := Rect2(rcv.position.x + 6.0, rcv.position.y + 6.0, 48.0, 12.0)
	c.draw_rect(dial, Color(C_HOT, 0.35) if power else Color(0, 0, 0, 0.5))
	for k in 9:
		var tx := dial.position.x + 3.0 + k * 5.25
		c.draw_line(Vector2(tx, dial.end.y - 1.0), Vector2(tx, dial.end.y - (4.0 if k % 2 == 0 else 2.5)), Color(line, 0.9), 1.0)
	var ptr := dial.position.x + dial.size.x * (0.5 + 0.4 * sin(flicker * 0.37))
	c.draw_line(Vector2(ptr, dial.position.y), Vector2(ptr, dial.end.y), C_HOT if power else line, 1.0)
	c.draw_circle(Vector2(rcv.end.x - 14.0, rcv.get_center().y), 8.0, line)
	c.draw_circle(Vector2(rcv.end.x - 14.0, rcv.get_center().y), 5.0, dark)
	c.draw_circle(Vector2(rcv.end.x - 30.0, rcv.get_center().y + 4.0), 3.5, line)

	# sluchawki na haczyku
	var hk := Vector2(x0 + 96.0, y0 + 74.0)
	c.draw_line(hk, hk + Vector2(0, 4), line, 1.5)
	c.draw_arc(hk + Vector2(0, 14), 9.0, PI, TAU, 12, line, 1.5)
	c.draw_rect(Rect2(hk.x - 12.0, hk.y + 12.0, 5.0, 9.0), line)
	c.draw_rect(Rect2(hk.x + 7.0, hk.y + 12.0, 5.0, 9.0), line)

	# monitor kineskopowy z malym widmem
	c.draw_rect(scr.grow(5.0), dark)
	c.draw_rect(scr.grow(5.0), line, false, 1.5)
	c.draw_rect(Rect2(scr.get_center().x - 8.0, scr.end.y + 5.0, 16.0, desk_y - scr.end.y - 5.0), line)
	if power:
		c.draw_rect(scr, Color(cm, 0.85))
		for k in 14:
			var bh := 3.0 + 22.0 * _rnd(tick * 5 + k * 13) * (1.4 if absf(k - 9) < 2 else 0.6)
			c.draw_rect(Rect2(scr.position.x + 3.0 + k * 4.2, scr.end.y - 3.0 - bh, 3.0, bh), Color(dark, 0.8))
	else:
		c.draw_rect(scr, Color(0.02, 0.025, 0.03))

	# krzeslo (oparcie widac od tylu)
	var ch := _radio_chair(r)
	if not (op_room == R_RADIO and op_path.is_empty()):
		c.draw_rect(Rect2(ch.x - 17.0, ch.y - 52.0, 34.0, 28.0), dark)
		c.draw_rect(Rect2(ch.x - 17.0, ch.y - 52.0, 34.0, 28.0), line, false, 1.5)
	c.draw_rect(Rect2(ch.x - 2.0, ch.y - 24.0, 4.0, 16.0), line)
	c.draw_line(Vector2(ch.x - 14.0, ch.y - 2.0), Vector2(ch.x + 14.0, ch.y - 2.0), line, 2.0)
	c.draw_circle(Vector2(ch.x - 14.0, ch.y), 2.5, line)
	c.draw_circle(Vector2(ch.x + 14.0, ch.y), 2.5, line)


func _draw_contents(c: CanvasItem, i: int, r: Rect2, cm: Color, cd: Color) -> void:
	var fl := r.end.y - 8.0
	match i:
		R_BED:
			c.draw_rect(Rect2(r.position.x + 24.0, fl - 22.0, 110.0, 22.0), cd)
			c.draw_rect(Rect2(r.position.x + 24.0, fl - 34.0, 26.0, 12.0), cd)
			c.draw_rect(Rect2(r.position.x + 30.0, r.position.y + 34.0, 46.0, 40.0), Color(0.02, 0.03, 0.06))
			c.draw_rect(Rect2(r.position.x + 30.0, r.position.y + 34.0, 46.0, 40.0), cd, false, 2.0)
		R_RADIO:
			_draw_radio(c, r, fl, cm, cd)
		R_STORE:
			for j in 3:
				var y := r.position.y + 50.0 + j * 28.0
				c.draw_line(Vector2(r.position.x + 24.0, y), Vector2(r.position.x + 150.0, y), cd, 3.0)
				c.draw_rect(Rect2(r.position.x + 34.0 + j * 30.0, y - 16.0, 22.0, 14.0), cd)
		R_HALL:
			var open := pres_room == R_HALL or fake_room == R_HALL
			var door := Rect2(r.end.x - 44.0, fl - 84.0, 30.0, 84.0)
			c.draw_rect(door, Color(C_ODD, 0.25) if open else cd)
			c.draw_rect(door, cd, false, 2.0)
		R_K7:
			# stara konsola i szpule tasm (kreca sie, gdy odsluchujesz)
			c.draw_rect(Rect2(r.position.x + 16.0, fl - 30.0, 96.0, 30.0), cd)
			c.draw_rect(Rect2(r.position.x + 26.0, fl - 66.0, 56.0, 32.0), Color(0.05, 0.04, 0.07))
			c.draw_rect(Rect2(r.position.x + 26.0, fl - 66.0, 56.0, 32.0), cd, false, 2.0)
			var spin := flicker * (3.0 if act_id == "tape" else 0.0)
			for j in 2:
				var cc := Vector2(r.position.x + 150.0, r.position.y + 48.0 + j * 40.0)
				c.draw_arc(cc, 14.0, 0.0, TAU, 20, cd, 2.0)
				c.draw_line(cc, cc + Vector2(cos(spin + j), sin(spin + j)) * 12.0, cd, 2.0)
		R_BASE:
			var g := Rect2(r.get_center().x - 60.0, fl - 56.0, 120.0, 56.0)
			c.draw_rect(g, cd)
			if power:
				var ph := int(flicker * 6.0) % 3
				c.draw_rect(Rect2(g.position.x + 20.0 + ph * 30.0, g.position.y + 20.0, 14.0, 14.0), cm)
