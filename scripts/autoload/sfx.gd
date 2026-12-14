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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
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
	_sounds["win"] = _gen_seq([523.0, 659.0, 784.0, 659.0, 784.0, 1047.0, 1319.0], 0.12, "square", 0.22)
	_sounds["lose"] = _gen_seq([392.0, 330.0, 262.0, 196.0], 0.18, "saw", 0.25)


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
