extends Node3D
## Loads every sound in res://assets/audio and plays cues: one-shots (2D or positional 3D),
## loops (hum, alarm, flatline) and timed rhythms (heart monitor, CPR metronome).
## Drop better .ogg files in with the same names and they're used automatically.

const AUDIO_DIR := "res://assets/audio/"
const LOOPING := ["amb_hum", "alarm", "flatline"]

var streams := {}
var loops := {}
var _monitor_timer: Timer
var _metronome_timer: Timer


func _ready() -> void:
	var dir := DirAccess.open(AUDIO_DIR)
	if dir:
		for f in dir.get_files():
			# Exported builds list "x.ogg.import"; the editor lists "x.ogg". Handle both.
			var file: String = f.trim_suffix(".import")
			if file.ends_with(".ogg") or file.ends_with(".wav"):
				var key := file.get_basename()
				if not streams.has(key):
					var res := load(AUDIO_DIR + file)
					if res is AudioStream:
						streams[key] = res
	for key in LOOPING:
		if streams.has(key) and streams[key] is AudioStreamOggVorbis:
			(streams[key] as AudioStreamOggVorbis).loop = true
	_monitor_timer = Timer.new()
	add_child(_monitor_timer)
	_monitor_timer.timeout.connect(func() -> void: play("monitor_beep", -12.0))
	_metronome_timer = Timer.new()
	add_child(_metronome_timer)
	_metronome_timer.timeout.connect(func() -> void: play("metronome", -6.0))


func play(cue: String, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if not streams.has(cue):
		return null
	var p := AudioStreamPlayer.new()
	p.stream = streams[cue]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p


func play_at(cue: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	if not streams.has(cue):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[cue]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 3.0
	p.max_db = 6.0
	add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
	return p


func start_loop(cue: String, volume_db := 0.0, fade_in := 0.0) -> void:
	if loops.has(cue) or not streams.has(cue):
		return
	var p := AudioStreamPlayer.new()
	p.stream = streams[cue]
	p.volume_db = -60.0 if fade_in > 0.0 else volume_db
	add_child(p)
	p.play()
	loops[cue] = p
	if fade_in > 0.0:
		create_tween().tween_property(p, "volume_db", volume_db, fade_in)


func stop_loop(cue: String, fade := 0.25) -> void:
	if not loops.has(cue):
		return
	var p: AudioStreamPlayer = loops[cue]
	loops.erase(cue)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)


func set_loop_pitch(cue: String, pitch: float) -> void:
	if loops.has(cue):
		(loops[cue] as AudioStreamPlayer).pitch_scale = pitch


func start_monitor(bpm: float) -> void:
	_monitor_timer.wait_time = 60.0 / bpm
	_monitor_timer.start()


func stop_monitor() -> void:
	_monitor_timer.stop()


func start_metronome(bpm: float) -> void:
	_metronome_timer.wait_time = 60.0 / bpm
	_metronome_timer.start()


func stop_metronome() -> void:
	_metronome_timer.stop()


func stop_all_loops() -> void:
	for cue in loops.keys():
		stop_loop(cue, 0.5)
	stop_monitor()
	stop_metronome()
