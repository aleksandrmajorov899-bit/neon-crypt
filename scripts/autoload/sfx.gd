extends Node
## Звуки (autoload). Все звуки генерируются кодом при запуске —
## синтез простых волн (квадрат, пила, синус, шум) с затуханием.
## Это избавляет от звуковых файлов и даёт «ретро» звучание.

const RATE := 22050
const POOL_SIZE := 16

var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_play: Dictionary = {}
var music: AudioStreamPlayer
var _music_thread: Thread


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Отдельные звуковые шины для музыки и эффектов — чтобы регулировать громкость
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	# имя: [частота начала, частота конца, длительность, форма волны, громкость]
	_sounds["shoot"] = _gen(900, 420, 0.08, "square", 0.22)
	_sounds["smg"] = _gen(1100, 600, 0.05, "square", 0.16)
	_sounds["shotgun"] = _gen(900, 120, 0.18, "noise", 0.4)
	_sounds["laser"] = _gen(1500, 200, 0.25, "saw", 0.25)
	_sounds["blade"] = _gen(3000, 600, 0.12, "noise", 0.3)
	_sounds["rocket"] = _gen(220, 90, 0.25, "square", 0.25)
	_sounds["explode"] = _gen(600, 40, 0.45, "noise", 0.55)
	_sounds["hit"] = _gen(320, 160, 0.05, "square", 0.15)
	_sounds["hurt"] = _gen(420, 90, 0.28, "saw", 0.4)
	_sounds["enemy_shoot"] = _gen(640, 320, 0.09, "tri", 0.18)
	_sounds["die"] = _gen(1200, 80, 0.22, "noise", 0.35)
	_sounds["pickup"] = _gen(600, 1300, 0.12, "square", 0.2)
	_sounds["door"] = _gen(140, 70, 0.25, "square", 0.3)
	_sounds["dash"] = _gen(300, 900, 0.12, "sine", 0.3)
	_sounds["portal"] = _gen(200, 1200, 0.7, "sine", 0.35)
	_sounds["ui"] = _gen(800, 800, 0.05, "square", 0.15)
	_sounds["empty"] = _gen(160, 140, 0.06, "square", 0.2)
	_sounds["boss"] = _gen(90, 50, 0.9, "saw", 0.45)
	_sounds["clear"] = _gen_seq([523.0, 659.0, 784.0, 1047.0], 0.08, "square", 0.2)
	_sounds["ult"] = _gen(150, 2400, 0.9, "sine", 0.45)
	_sounds["win"] = _gen_seq([523.0, 659.0, 784.0, 659.0, 784.0, 1047.0, 1319.0], 0.12, "square", 0.22)
	_sounds["lose"] = _gen_seq([392.0, 330.0, 262.0, 196.0], 0.18, "saw", 0.25)

	# Музыка генерируется в отдельном потоке, чтобы не тормозить запуск
	music = AudioStreamPlayer.new()
	music.volume_db = -6.0
	music.bus = "Music"
	add_child(music)
	Global.apply_audio()
	if OS.has_feature("web"):
		# В браузерной сборке без потоков генерируем музыку чуть позже в основном потоке
		get_tree().create_timer(0.5).timeout.connect(_build_music)
	else:
		_music_thread = Thread.new()
		_music_thread.start(_build_music)


## Проиграть звук по имени. pitch_var — случайный разброс высоты тона.
func play(sound_name: String, pitch_var := 0.08) -> void:
	if not _sounds.has(sound_name):
		return
	# Не играем один и тот же звук чаще, чем раз в 35 мс (иначе автомат «хрипит»)
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound_name, -1000)) < 35:
		return
	_last_play[sound_name] = now
	var p := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = _sounds[sound_name]
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## Генерация одного звука: частота плавно меняется от f0 к f1.
func _gen(f0: float, f1: float, dur: float, wave: String, vol: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var noise_val := 0.0
	for i in n:
		var t := float(i) / n
		var f := lerpf(f0, f1, t)
		phase += f / RATE
		if phase >= 1.0:
			phase -= 1.0
			noise_val = randf() * 2.0 - 1.0
		var s := _wave(wave, phase, noise_val)
		var env := minf(1.0, t * 40.0) * pow(1.0 - t, 1.6)  # быстрая атака, плавное затухание
		data.encode_s16(i * 2, int(clampf(s * env * vol, -1.0, 1.0) * 32767.0))
	return _make_stream(data)


## Последовательность нот (мелодия), например для «комната зачищена».
func _gen_seq(notes: Array, note_dur: float, wave: String, vol: float) -> AudioStreamWAV:
	var per_note := int(RATE * note_dur)
	var data := PackedByteArray()
	data.resize(per_note * notes.size() * 2)
	var idx := 0
	for f in notes:
		var phase := 0.0
		for i in per_note:
			var t := float(i) / per_note
			phase = fmod(phase + float(f) / RATE, 1.0)
			var s := _wave(wave, phase, 0.0)
			var env := minf(1.0, t * 30.0) * (1.0 - t * 0.7)
			data.encode_s16(idx * 2, int(clampf(s * env * vol, -1.0, 1.0) * 32767.0))
			idx += 1
	return _make_stream(data)


func _wave(wave: String, phase: float, noise_val: float) -> float:
	match wave:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"saw":
			return phase * 2.0 - 1.0
		"sine":
			return sin(TAU * phase)
		"tri":
			return 1.0 - 4.0 * absf(phase - 0.5)
		"noise":
			return noise_val
	return 0.0


func _make_stream(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


# ===================== Музыка =====================
## Синтвейв-петля: 4 такта, аккорды Am–F–C–G, 118 ударов в минуту.
## Бас восьмыми, арпеджио шестнадцатыми, бочка, малый барабан и хэты.
func _build_music() -> void:
	var bpm := 118.0
	var step := 60.0 / bpm / 4.0          # длительность шестнадцатой
	var total_steps := 64
	var n := int(total_steps * step * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var chords := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
	for bar in 4:
		var ch: Array = chords[bar]
		var root: int = ch[0] - 24
		for i in 16:
			var t0 := (bar * 16 + i) * step
			if i % 2 == 0:
				var bass_note := root + (12 if i % 4 == 2 else 0)
				_note(buf, t0, step * 1.8, _midi(bass_note), true, 0.2)
			var arp_note: int = ch[i % 3] + (12 if (i / 4) % 2 == 1 else 0)
			_note(buf, t0, step * 0.85, _midi(arp_note), false, 0.055)
			if i % 4 == 0:
				_kick(buf, t0)
			if i % 8 == 4:
				_snare(buf, t0)
			if i % 2 == 1:
				_hat(buf, t0, 0.05 if i % 4 == 3 else 0.03)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var w := _make_stream(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	call_deferred("_on_music_ready", w)


func _on_music_ready(stream: AudioStreamWAV) -> void:
	if _music_thread != null:
		_music_thread.wait_to_finish()
	music.stream = stream
	music.play()


func _midi(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


## Нота: пила с фильтром (бас) или квадрат (арпеджио). Индекс по модулю — петля бесшовная.
func _note(buf: PackedFloat32Array, t0: float, dur: float, freq: float, is_bass: bool, vol: float) -> void:
	var n := buf.size()
	var start := int(t0 * RATE)
	var count := int(dur * RATE)
	var phase := 0.0
	var y := 0.0
	for i in count:
		phase = fmod(phase + freq / RATE, 1.0)
		var t := float(i) / RATE
		var env := minf(1.0, t * 200.0) * exp(-t * (6.0 if is_bass else 14.0))
		var x: float
		if is_bass:
			x = phase * 2.0 - 1.0
			y += (x - y) * 0.12          # простой фильтр низких частот
			x = y
		else:
			x = 1.0 if phase < 0.5 else -1.0
		var idx := (start + i) % n
		buf[idx] += x * env * vol


func _kick(buf: PackedFloat32Array, t0: float) -> void:
	var n := buf.size()
	var start := int(t0 * RATE)
	var phase := 0.0
	for i in int(0.2 * RATE):
		var t := float(i) / RATE
		phase += lerpf(130.0, 40.0, minf(1.0, t / 0.12)) / RATE
		buf[(start + i) % n] += sin(TAU * phase) * exp(-t * 18.0) * 0.5


func _snare(buf: PackedFloat32Array, t0: float) -> void:
	var n := buf.size()
	var start := int(t0 * RATE)
	for i in int(0.16 * RATE):
		var t := float(i) / RATE
		var v := (randf() * 2.0 - 1.0) * 0.7 + sin(TAU * 190.0 * t) * 0.3
		buf[(start + i) % n] += v * exp(-t * 22.0) * 0.22


func _hat(buf: PackedFloat32Array, t0: float, vol: float) -> void:
	var n := buf.size()
	var start := int(t0 * RATE)
	var prev := 0.0
	for i in int(0.04 * RATE):
		var t := float(i) / RATE
		var r := randf() * 2.0 - 1.0
		buf[(start + i) % n] += (r - prev) * exp(-t * 90.0) * vol   # разность соседних отсчётов = «высокие частоты»
		prev = r
