extends RefCounted
## Muzyka liczona w kodzie. Nic tu nie jest nagraniem: kazdy dzwiek powstaje z sinusow,
## szumu i filtrow. main.gd ustawia "mode" (utwor) oraz na biezaco "dread" (niepokoj 0..1)
## i "presence" (obecnosc w stacji 0..1).
##   mode 0 = ekran tytulowy i dzien: melancholijny motyw nad cieplymi akordami
##   mode 1 = Rozdzial I, fale krotkie: dron, dlugie tony, metaliczne dzwieki, szum eteru
##   mode 2 = Rozdzial II, pasmo glebokie: woda, sonar, skrzypienie metalu, spiew z glebi
##   mode 3 = Rozdzial III, martwe pasmo: prawie cisza, wysokie tony, puls, zaklocenia

const SR := 22050.0
const MASTER := 0.9
const MODE_GAIN: Array[float] = [1.6, 1.0, 0.9, 2.0]   # wyrownanie glosnosci utworow

# --- strojenie wspolne ---
const ROOT := 55.0                                       # A1
const SCALE: Array[int] = [0, 3, 5, 7, 10, 12, 15]      # spokojnie: A-moll pentatonika
const SCALE_DREAD: Array[int] = [0, 1, 3, 6, 7, 8, 13]  # niepokoj: mala sekunda i tryton

# --- rozdzial I ---
const R1_PAD_GAP := Vector2(3.5, 7.0)     # co ile sekund nowy dlugi ton
const R1_PING_GAP := Vector2(6.0, 13.0)   # co ile sekund metaliczny dzwiek

# --- rozdzial II ---
const R2_ROOT := 36.71                    # D1: dron pod woda
const R2_SONAR_GAP := Vector2(7.0, 14.0)
const R2_CREAK_GAP := Vector2(5.0, 12.0)
const R2_WHALE_GAP := Vector2(9.0, 18.0)

# --- rozdzial III ---
const R3_TONE_GAP := Vector2(4.0, 9.0)
const R3_PULSE_GAP := Vector2(2.0, 9.0)
const R3_SWELL_GAP := Vector2(10.0, 20.0)

# --- ekran tytulowy ---
const T_STEP := 0.86                      # odstep nut motywu (s)
const T_CHORDS: Array = [[0, 3, 7], [-4, 0, 3], [3, 7, 10], [-2, 2, 5]]   # Am, F, C, G (od A)
const T_MOTIF: Array[int] = [0, 2, 1, 2, 0, 1, 2, 1]                      # ktore nuty akordu

var mode := 1
var dread := 0.0
var presence := 0.0

var t := 0.0
var _pres := 0.0


class Voice:
	var freq := 220.0
	var freq2 := 220.0      # do glissanda
	var ph := 0.0
	var ph2 := 0.0
	var age := 0.0
	var life := 10.0
	var amp := 0.05


# wspolne stany
var d_ph := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
var d_lp := 0.0
var d_lp2 := 0.0
var voices: Array[Voice] = []
var pad_cd := 1.5
var p_on := false
var p_c := 0.0
var p_m := 0.0
var p_f := 440.0
var p_env := 0.0
var ping_cd := 4.0
var n_lp := 0.0
var n_hp := 0.0
var n_hpx := 0.0
var hb_t := 0.0
var hb_ph := 0.0

# rozdzial II
var creak_cd := 3.0
var creak_t := -1.0
var creak_len := 1.0
var creak_f := 300.0
var creak_imp := 0.0
var rz1 := 0.0
var rz2 := 0.0
var whale: Voice = null
var whale_cd := 6.0
var bub_cd := 3.0
var bub_t := -1.0
var bub_ph := 0.0
var bub_left := 0
var wl := 0.0                # filtr "wody" na echu sonaru

# rozdzial III
var pulse_cd := 2.0
var pulse_t := -1.0
var pulse_ph := 0.0
var swell_cd := 8.0
var swell_t := -1.0
var swell_len := 2.5
var swell_ph := 0.0
var glitch_left := 0
var glitch_hold := 0.0
var glitch_cd := 6.0
var drop_t := 0.0

# ekran tytulowy
var step_t := 0.0
var step_i := 0
var chord_i := 0
var notes: Array[Voice] = []
var crackle := 0.0

# echo i poglos
var echo := PackedFloat32Array()
var echo_i := 0
var echo_len := 9261
var comb_buf := PackedFloat32Array()
var comb_off := PackedInt32Array()
var comb_i := PackedInt32Array()
var comb_lp := PackedFloat32Array()
const COMB_LEN: Array[int] = [1116, 1188, 1277, 1356]


func _init() -> void:
	echo.resize(int(SR * 1.0))
	var total := 0
	for n in COMB_LEN:
		comb_off.append(total)
		total += n
	comb_buf.resize(total)
	comb_i.resize(COMB_LEN.size())
	comb_lp.resize(COMB_LEN.size())


func set_mode(m: int) -> void:
	mode = m
	match m:
		0:
			echo_len = int(SR * 0.43)
		2:
			echo_len = int(SR * 0.9)
		3:
			echo_len = int(SR * 0.61)
		_:
			echo_len = int(SR * 0.42)


func next() -> float:
	t += 1.0 / SR
	_pres = lerpf(_pres, presence, 0.00005)
	var out := 0.0
	match mode:
		0:
			out = _title()
		2:
			out = _deep()
		3:
			out = _dead()
		_:
			out = _short()
	return tanh(out * 1.6 * MODE_GAIN[clampi(mode, 0, 3)]) * MASTER


# ---------------------------------------------------------------- narzedzia

func _pick(octave_mul: float, base: float = ROOT) -> float:
	var sc := SCALE_DREAD if randf() < dread * 0.8 else SCALE
	return base * octave_mul * pow(2.0, sc.pick_random() / 12.0)


func _reverb(x: float, fb: float) -> float:
	var wet := 0.0
	for c in COMB_LEN.size():
		var i := comb_i[c]
		var y := comb_buf[comb_off[c] + i]
		comb_lp[c] += 0.45 * (y - comb_lp[c])
		comb_buf[comb_off[c] + i] = x + comb_lp[c] * fb
		comb_i[c] = (i + 1) % COMB_LEN[c]
		wet += y
	return wet


func _echo(x: float, fb: float, damp: float) -> float:
	var e := echo[echo_i]
	wl += damp * (e - wl)          # damp < 1: kazde odbicie ciemniejsze
	echo[echo_i] = x + wl * fb
	echo_i = (echo_i + 1) % echo_len
	return e


func _noise(center: float, amp: float) -> float:
	var nz := randf() * 2.0 - 1.0
	n_lp += (1.0 - exp(-TAU * maxf(center, 40.0) / SR)) * (nz - n_lp)
	n_hp = 0.97 * (n_hp + n_lp - n_hpx)
	n_hpx = n_lp
	return n_hp * amp


func _heartbeat(freq: float, period: float, amp: float) -> float:
	if _pres <= 0.05:
		return 0.0
	hb_t += 1.0 / SR
	if hb_t > period:
		hb_t = 0.0
	var b1 := exp(-hb_t * 18.0)
	var b2 := exp(-maxf(hb_t - 0.24, 0.0) * 18.0) * (1.0 if hb_t > 0.24 else 0.0)
	hb_ph = fmod(hb_ph + TAU * freq / SR, TAU)
	return sin(hb_ph) * (b1 + 0.7 * b2) * amp * _pres


func _drone(base: float, det: float, cut: float, amp: float) -> float:
	var dt := 1.0 / SR
	var dr := 0.0
	for h in 4:
		var f := base * (h + 1)
		d_ph[h * 2] = fmod(d_ph[h * 2] + TAU * f * dt, TAU)
		d_ph[h * 2 + 1] = fmod(d_ph[h * 2 + 1] + TAU * (f + det * (h + 1)) * dt, TAU)
		dr += (sin(d_ph[h * 2]) + sin(d_ph[h * 2 + 1])) * 0.22 / (h + 1)
	var k := 1.0 - exp(-TAU * cut / SR)
	d_lp += k * (dr - d_lp)
	d_lp2 += k * (d_lp - d_lp2)
	return d_lp2 * amp


func _pad(gap: Vector2, oct: Array, maxn: int, detune: float) -> float:
	var dt := 1.0 / SR
	pad_cd -= dt
	if pad_cd <= 0.0:
		pad_cd = randf_range(gap.x, gap.y)
		if voices.size() < maxn:
			var v := Voice.new()
			v.freq = _pick(float(oct.pick_random()))
			v.life = randf_range(9.0, 15.0)
			v.amp = randf_range(0.035, 0.06)
			voices.append(v)
	var pad := 0.0
	for i in range(voices.size() - 1, -1, -1):
		var v := voices[i]
		v.age += dt
		if v.age >= v.life:
			voices.remove_at(i)
			continue
		var env := sin(PI * v.age / v.life)
		env = env * env
		v.ph = fmod(v.ph + TAU * v.freq * dt, TAU)
		v.ph2 = fmod(v.ph2 + TAU * v.freq * (1.0 + detune) * dt, TAU)
		pad += (sin(v.ph) + 0.7 * sin(v.ph2) + 0.15 * sin(v.ph * 3.0)) * env * v.amp
	return pad


func _ping(gap: Vector2, oct: float, ratio: float, index: float, decay: float, amp: float) -> float:
	var dt := 1.0 / SR
	ping_cd -= dt * (1.0 + 1.5 * dread)
	if ping_cd <= 0.0:
		ping_cd = randf_range(gap.x, gap.y)
		p_on = true
		p_f = _pick(oct) * (0.5 if _pres > 0.5 else 1.0)
		p_env = 1.0
		p_c = 0.0
		p_m = 0.0
	if not p_on:
		return 0.0
	p_env *= 1.0 - decay / SR
	p_m = fmod(p_m + TAU * p_f * ratio * dt, TAU)
	p_c = fmod(p_c + TAU * p_f * dt + sin(p_m) * index * p_env * dt * 60.0, TAU)
	if p_env < 0.0005:
		p_on = false
	return sin(p_c) * p_env * amp


# ---------------------------------------------------------------- rozdzial I: fale krotkie

func _short() -> float:
	var breath := 0.5 + 0.5 * sin(TAU * 0.04 * t)
	var drone := _drone(ROOT * (1.0 - 0.03 * _pres), 0.12 + 0.9 * _pres + 0.25 * dread,
		lerpf(180.0, 520.0, breath) * (1.0 - 0.4 * _pres), 0.55)
	var pad := _pad(R1_PAD_GAP, [4.0, 4.0, 2.0], 3, 0.0035 + 0.01 * _pres)
	var ping := _ping(R1_PING_GAP, 8.0, 1.414, 2.5, 2.2, 0.09)
	var e := _echo(ping, 0.42 + 0.2 * dread, 1.0)
	var nc := 700.0 + 450.0 * sin(TAU * 0.023 * t) + 250.0 * sin(TAU * 0.061 * t)
	var noise := _noise(nc, 0.035 + 0.06 * _pres + 0.02 * dread)
	var hb := _heartbeat(48.0, 1.15, 0.35)
	var wet := _reverb(pad + ping * 0.6 + e * 0.5, 0.82)
	return drone + pad * 0.6 + wet * 0.18 + ping + e * 0.6 + noise + hb


# ---------------------------------------------------------------- rozdzial II: pasmo glebokie

func _deep() -> float:
	var dt := 1.0 / SR
	var swell := 0.5 + 0.5 * sin(TAU * 0.03 * t)
	# niski dron z dudnieniem cisnienia
	var drone := _drone(R2_ROOT * (1.0 - 0.06 * _pres), 0.05 + 0.6 * _pres + 0.15 * dread,
		lerpf(90.0, 230.0, swell), 0.85)
	var press := (sin(TAU * 73.4 * t) + sin(TAU * (74.1 + 0.6 * dread) * t)) * 0.03 * (0.6 + 0.4 * swell)

	# sonar: czysty ton, a jego echo za kazdym razem ciemnieje, jak pod woda
	var sonar := _ping(R2_SONAR_GAP, 16.0, 1.0, 0.0, 1.6, 0.11)
	var e := _echo(sonar, 0.55 + 0.15 * dread, 0.18)

	# skrzypienie metalu: nieregularne uderzenia przez rezonator, ktorego ton opada
	creak_cd -= dt * (1.0 + 1.5 * dread + 2.0 * _pres)
	if creak_cd <= 0.0 and creak_t < 0.0:
		creak_cd = randf_range(R2_CREAK_GAP.x, R2_CREAK_GAP.y)
		creak_t = 0.0
		creak_len = randf_range(0.6, 1.4)
		creak_f = randf_range(260.0, 520.0)
	var creak := 0.0
	if creak_t >= 0.0:
		creak_t += dt
		var x := 0.0
		creak_imp -= dt
		if creak_imp <= 0.0:
			creak_imp = randf_range(0.012, 0.045)
			x = randf_range(0.5, 1.0)
		var f := creak_f * (1.0 - 0.55 * creak_t / creak_len)
		var r := 0.996
		var y := 2.0 * r * cos(TAU * f / SR) * rz1 - r * r * rz2 + x * (1.0 - r) * 6.0
		rz2 = rz1
		rz1 = y
		creak = y * sin(PI * minf(creak_t / creak_len, 1.0)) * 0.5
		if creak_t >= creak_len:
			creak_t = -1.0

	# spiew z glebi: ton, ktory powoli slizga sie miedzy dwiema nutami
	whale_cd -= dt
	if whale == null and whale_cd <= 0.0:
		whale_cd = randf_range(R2_WHALE_GAP.x, R2_WHALE_GAP.y)
		whale = Voice.new()
		whale.freq = _pick(4.0, R2_ROOT * 1.5)
		whale.freq2 = _pick(4.0, R2_ROOT * 1.5)
		whale.life = randf_range(4.0, 6.5)
	var wh := 0.0
	if whale != null:
		whale.age += dt
		var k := whale.age / whale.life
		var f := lerpf(whale.freq, whale.freq2, smoothstep(0.2, 0.8, k)) * (1.0 + 0.006 * sin(TAU * 5.0 * t))
		whale.ph = fmod(whale.ph + TAU * f * dt, TAU)
		var env := sin(PI * k)
		wh = (sin(whale.ph) + 0.3 * sin(whale.ph * 2.0)) * env * env * 0.07
		if whale.age >= whale.life:
			whale = null

	# babelki: krotkie cwierkniecia w gore, w grupkach
	bub_cd -= dt
	if bub_cd <= 0.0 and bub_left == 0:
		bub_cd = randf_range(6.0, 15.0)
		bub_left = randi_range(2, 5)
	var bub := 0.0
	if bub_left > 0:
		if bub_t < 0.0 and randf() < 0.0008:
			bub_t = 0.0
		if bub_t >= 0.0:
			bub_t += dt
			bub_ph = fmod(bub_ph + TAU * lerpf(380.0, 950.0, bub_t / 0.045) * dt, TAU)
			bub = sin(bub_ph) * (1.0 - bub_t / 0.045) * 0.05
			if bub_t >= 0.045:
				bub_t = -1.0
				bub_left -= 1

	var rumble := _noise(110.0 + 60.0 * swell, 0.09 + 0.08 * _pres)
	var hb := _heartbeat(40.0, 1.4, 0.45)
	var wet := _reverb(wh + sonar * 0.7 + creak * 0.4, 0.86)
	return drone + press + sonar + e * 0.7 + creak + wh * 0.7 + wet * 0.22 + bub + rumble + hb


# ---------------------------------------------------------------- rozdzial III: martwe pasmo

func _dead() -> float:
	var dt := 1.0 / SR
	# cisza, ktora czasem robi sie jeszcze glebsza
	if drop_t > 0.0:
		drop_t -= dt
	elif randf() < (0.0000015 + 0.000006 * _pres):   # srednio raz na ~30 s, przy obecnosci czesciej
		drop_t = randf_range(1.0, 3.0)

	# wysokie, ledwo slyszalne tony, ktore o siebie trą
	pad_cd -= dt
	if pad_cd <= 0.0:
		pad_cd = randf_range(R3_TONE_GAP.x, R3_TONE_GAP.y)
		if voices.size() < 2:
			var v := Voice.new()
			v.freq = _pick(32.0 if _pres < 0.5 else 16.0)
			v.life = randf_range(8.0, 15.0)
			v.amp = randf_range(0.012, 0.022)
			voices.append(v)
	var tones := 0.0
	for i in range(voices.size() - 1, -1, -1):
		var v := voices[i]
		v.age += dt
		if v.age >= v.life:
			voices.remove_at(i)
			continue
		var env := sin(PI * v.age / v.life)
		v.ph = fmod(v.ph + TAU * v.freq * dt, TAU)
		v.ph2 = fmod(v.ph2 + TAU * v.freq * 1.0021 * dt, TAU)
		tones += (sin(v.ph) + sin(v.ph2)) * env * env * v.amp

	# nieregularny niski puls
	pulse_cd -= dt * (1.0 + 2.0 * _pres)
	if pulse_cd <= 0.0:
		pulse_cd = randf_range(R3_PULSE_GAP.x, R3_PULSE_GAP.y)
		pulse_t = 0.0
	var pulse := 0.0
	if pulse_t >= 0.0:
		pulse_t += dt
		pulse_ph = fmod(pulse_ph + TAU * 44.0 * dt, TAU)
		pulse = sin(pulse_ph) * exp(-pulse_t * 9.0) * 0.5
		if pulse_t > 0.6:
			pulse_t = -1.0

	# narastanie urwane w pol: jak nagranie puszczone od tylu
	swell_cd -= dt
	if swell_cd <= 0.0 and swell_t < 0.0:
		swell_cd = randf_range(R3_SWELL_GAP.x, R3_SWELL_GAP.y)
		swell_t = 0.0
		swell_len = randf_range(1.8, 3.2)
	var sw := 0.0
	if swell_t >= 0.0:
		swell_t += dt
		var k := swell_t / swell_len
		swell_ph = fmod(swell_ph + TAU * ROOT * 4.0 * pow(2.0, 1.0 / 12.0) * dt, TAU)
		sw = (sin(swell_ph) * 0.6 + (randf() * 2.0 - 1.0) * 0.4) * pow(k, 3.0) * 0.12
		if swell_t >= swell_len:
			swell_t = -1.0

	# zaklocenia cyfrowe: krotkie serie trzasku
	glitch_cd -= dt * (1.0 + 3.0 * _pres + dread)
	if glitch_cd <= 0.0 and glitch_left == 0:
		glitch_cd = randf_range(4.0, 11.0)
		glitch_left = int(SR * randf_range(0.02, 0.09))
	var gl := 0.0
	if glitch_left > 0:
		glitch_left -= 1
		if glitch_left % 37 == 0:
			glitch_hold = randf_range(-1.0, 1.0)
		gl = glitch_hold * 0.06

	var hiss := _noise(3000.0, 0.012)
	var e := _echo(sw * 0.5 + gl * 0.3, 0.35, 1.0)
	var wet := _reverb(tones + sw * 0.3, 0.88)
	var hb := _heartbeat(52.0, 0.9, 0.3)
	var out := tones + wet * 0.25 + pulse + sw + e * 0.4 + gl + hiss + hb
	if drop_t > 0.0:
		out *= 0.05
	return out


# ---------------------------------------------------------------- ekran tytulowy

func _title() -> float:
	var dt := 1.0 / SR
	step_t += dt
	if step_t >= T_STEP:
		step_t = 0.0
		var chord: Array = T_CHORDS[chord_i]
		var idx: int = T_MOTIF[step_i % T_MOTIF.size()]
		if randf() > 0.12:          # czasem nuta milknie: motyw nigdy nie brzmi identycznie
			var n := Voice.new()
			n.freq = ROOT * 4.0 * pow(2.0, int(chord[idx]) / 12.0)
			if step_i % 8 == 5 and randf() < 0.4:
				n.freq *= 2.0
			n.life = 2.8
			n.amp = 0.07
			notes.append(n)
		step_i += 1
		if step_i % 8 == 0:
			chord_i = (chord_i + 1) % T_CHORDS.size()
			# akord pod motywem: trzy dlugie tony
			for semi in chord:
				var v := Voice.new()
				v.freq = ROOT * 2.0 * pow(2.0, int(semi) / 12.0)
				v.life = T_STEP * 8.0 + 2.0
				v.amp = 0.035
				voices.append(v)
	var mel := 0.0
	for i in range(notes.size() - 1, -1, -1):
		var n := notes[i]
		n.age += dt
		if n.age >= n.life:
			notes.remove_at(i)
			continue
		n.ph = fmod(n.ph + TAU * n.freq * dt, TAU)
		var env := minf(n.age / 0.02, 1.0) * exp(-n.age * 1.6)
		mel += (sin(n.ph) + 0.25 * sin(n.ph * 2.0) + 0.1 * sin(n.ph * 3.0)) * env * n.amp
	var pad := 0.0
	for i in range(voices.size() - 1, -1, -1):
		var v := voices[i]
		v.age += dt
		if v.age >= v.life:
			voices.remove_at(i)
			continue
		var env := minf(v.age / 1.5, 1.0) * minf((v.life - v.age) / 2.0, 1.0)
		v.ph = fmod(v.ph + TAU * v.freq * dt, TAU)
		v.ph2 = fmod(v.ph2 + TAU * v.freq * 1.003 * dt, TAU)
		pad += (sin(v.ph) + sin(v.ph2)) * env * v.amp
	# trzaski starego radia
	crackle = 0.0
	if randf() < 0.0006:
		crackle = randf_range(-0.25, 0.25)
	var hiss := _noise(2500.0, 0.015)
	var e := _echo(mel, 0.38, 0.6)
	var wet := _reverb(mel + pad * 0.5, 0.84)
	return mel + e * 0.45 + pad * 0.8 + wet * 0.2 + crackle + hiss
