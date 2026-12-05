extends Node
## The "director": runs the story beat by beat and times every effect and sound.
##
##   MENU → INTRO → IMPACT → BLEED (pressure + tourniquet) → ARREST/CPR → RECOVERY → SUCCESS
##                                     ↘ bled out / reactor timer hits 0 → FAIL
##   …then the performance analytics dashboard.
##
## Training Mode: ARIA guides every step, shows markers, CPR metronome + live coaching.
## Certification Mode: ARIA is knocked offline by the impact — no help, strict 2:00 reactor timer.

enum Phase { MENU, INTRO, IMPACT, BLEED, CPR, RECOVERY, SUCCESS, FAIL, DASHBOARD }

const SHIP_TIME_CERT := 120.0
const SHIP_TIME_TRAIN := 180.0
const CPR_BPM := 110.0

var ship
var patient
var player
var audio
var fx
var bleed
var cpr
var tracker
var guide
var dashboard
var menu

var phase := Phase.MENU
var training := true
var ship_time_left := 0.0
var _timer_running := false
var _last_beep := -1
var _spark_loop := false
var _said_place_hint := false


func start() -> void:
	audio.start_loop("amb_hum", -10.0, 1.5)
	ship.set_normal_lights(true)
	patient.stand_at_console()
	menu.mode_chosen.connect(_on_mode_chosen)
	bleed.pressure_started.connect(_on_pressure)
	bleed.tourniquet_picked.connect(_on_tq_picked)
	bleed.tourniquet_placed.connect(_on_tq_placed)
	bleed.bleeding_controlled.connect(_on_bleeding_controlled)
	bleed.bled_out.connect(func() -> void: _fail("The engineer lost too much blood."))
	cpr.feedback.connect(_on_cpr_feedback)
	cpr.cpr_complete.connect(_on_cpr_complete)
	ship.set_status("Select a mode to begin")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


# ---------------------------------------------------------------- story

func _on_mode_chosen(is_training: bool) -> void:
	training = is_training
	tracker.begin(training)
	phase = Phase.INTRO
	ship.set_status("")
	if training:
		guide.appear()
		await _wait(0.7)
		guide.say("Hi, I'm ARIA, the medical AI aboard this ship. You're on medbay duty today. Stay sharp — anything can happen out here.")
		await _wait(5.5)
	else:
		ship.set_status("CERTIFICATION MODE — no assistance. Your performance will be graded.", Color(1.0, 0.6, 0.2))
		await _wait(4.0)
		ship.set_status("")
	_impact()


func _impact() -> void:
	phase = Phase.IMPACT
	var bp: Vector3 = ship.breach_point
	# --- 1. Build-up: something's coming ---
	audio.play("rumble_build", 0.0)
	ship.flicker(1.5)
	player.shake(0.008, 1.5)
	player.haptic("both", 0.15, 1.5)
	await _wait(1.6)

	# --- 2. IMPACT ---
	tracker.mark("impact")
	audio.play("impact_boom", 2.0)
	audio.play_at("debris_hit", bp, 4.0, 0.7)
	fx.screen_flash(player.view_camera(), Color(1.0, 0.9, 0.75), 0.85, 0.5)
	fx.light_burst(bp, Color(1.0, 0.55, 0.2), 22.0, 0.9, 10.0)
	fx.fireball(bp + Vector3(-0.2, 0, 0), 1.6)
	fx.shockwave(bp + Vector3(-0.15, 0, 0), Vector3.RIGHT)
	fx.sparks(bp, Vector3(-1, 0.3, 0), 220, 0.3, 7.0)
	fx.sparks(bp + Vector3(0, 0.5, 0.4), Vector3(-1, -0.2, 0.3), 90, 0.25, 5.0, false)
	fx.debris(bp, Vector3(-1, 0.1, 0.4), 10, audio)
	ship.breach()
	patient.fall()
	player.shake(0.07, 0.9)
	player.haptic("both", 1.0, 0.45)
	ship.set_normal_lights(false)
	ship.set_alarm(true)
	audio.start_loop("alarm", -16.0, 0.3)
	audio.play_at("hiss", bp, 2.0)
	fx.air_rush(bp, 2.4)
	fx.smoke(bp + Vector3(-0.3, 0, 0), 12.0, 40, Color(0.25, 0.22, 0.22), 0.12, 1.0)
	player.look_at_point(patient.cpr_point.global_position + Vector3(0.3, 0, 0), 1.2)
	if training:
		guide.say("IMPACT! Hull breach! Containing it now —")
	else:
		guide.glitch_offline()
	await _wait(0.6)
	audio.play("gasp", -8.0, 0.8)  # the engineer cries out
	await _wait(1.9)

	# --- 3. Breach sealed, reactor failing, engineer down ---
	ship.seal_breach()
	audio.play_at("seal", bp, 0.0)
	fx.sparks(ship.console_point, Vector3(-1, 0.4, 0), 120, 1.2, 3.5)
	audio.play_at("sparks", ship.console_point, 0.0)
	await _wait(0.9)
	ship.set_status("WARNING: REACTOR COOLANT FAILURE — ENGINEER REQUIRED", Color(1.0, 0.35, 0.25))
	ship_time_left = SHIP_TIME_TRAIN if training else SHIP_TIME_CERT
	ship.show_countdown(true)
	ship.set_countdown(ship_time_left)
	_timer_running = true
	_ambient_sparks()
	player.move_desktop_camera(Vector3(0.0, 1.05, 0.85), patient.cpr_point.global_position + Vector3(0.35, 0, 0), 1.2)
	_begin_bleed()


func _begin_bleed() -> void:
	phase = Phase.BLEED
	tracker.mark("bleed")
	audio.start_monitor(128.0)  # fast heart rate — shock from blood loss
	bleed.begin()
	if training:
		guide.say("The engineer is hit — severe bleeding from his right thigh! Kneel down. Put your hand on the wound and press hard (hold GRIP).")
		guide.show_marker("wound", patient.wound_point, Color(1.0, 0.25, 0.2), 0.07)


func _on_pressure() -> void:
	if not training:
		return
	guide.hide_marker("wound")
	guide.say("Good — keep pressure on it. Now grab the TOURNIQUET from the orange trauma kit with your other hand.")
	guide.show_marker("kit", bleed.tq_rolled, Color(1.0, 0.6, 0.1), 0.08)


func _on_tq_picked() -> void:
	if not training:
		return
	guide.hide_marker("kit")
	guide.say("Place it 2–3 inches ABOVE the wound — between the wound and his hip. Never on the knee. Let go of GRIP to place it.")
	guide.show_marker("tq", patient.tq_zone, Color(0.3, 1.0, 0.5), 0.1)


func _on_tq_placed(good: bool, reason: String) -> void:
	if not training:
		return
	if good:
		guide.hide_marker("tq")
		var extra := (reason + " ") if reason != "" else ""
		guide.say(extra + "Now TIGHTEN it: hold GRIP on the red windlass rod until the bleeding stops.")
		guide.show_marker("windlass", bleed.tq_applied, Color(1.0, 0.3, 0.3), 0.13)
	else:
		guide.say(reason + " Grab it from the kit and try again.")


func _on_bleeding_controlled() -> void:
	tracker.mark("bleed_controlled")
	audio.play("ui_click", -4.0, 0.7)
	if training:
		guide.clear_markers()
		guide.say("Bleeding controlled! In real life, write down the time the tourniquet went on. Keep watching him…")
	await _wait(3.5)
	if phase == Phase.BLEED:
		_begin_arrest()


func _begin_arrest() -> void:
	phase = Phase.CPR
	tracker.mark("arrest")
	audio.stop_monitor()
	audio.start_loop("flatline", -14.0)
	patient.set_arrest(true)
	cpr.begin()
	if training:
		guide.say("He's in CARDIAC ARREST — not breathing, no pulse! Start CPR NOW: both hands, one on top of the other, center of the chest. Push hard and fast — follow the beat.")
		guide.show_marker("chest", patient.cpr_point, Color(0.3, 0.9, 1.0), 0.09)
		audio.start_metronome(CPR_BPM)
	else:
		ship.set_status("PATIENT UNRESPONSIVE", Color(1.0, 0.35, 0.25))


func _on_cpr_feedback(text: String, kind: String) -> void:
	if not training:
		return
	if guide.markers.has("chest") and cpr.compressions.size() > 3:
		guide.hide_marker("chest")
	guide.coach_feedback(text, kind, patient.cpr_point)


func _on_cpr_complete() -> void:
	phase = Phase.RECOVERY
	tracker.mark("rosc")
	audio.stop_metronome()
	audio.stop_loop("flatline", 0.1)
	guide.clear_markers()
	audio.play("monitor_beep", -6.0)
	await _wait(0.5)
	audio.play("gasp", -2.0)
	audio.play("heartbeat", -4.0)
	patient.revive()
	audio.start_monitor(88.0)
	player.haptic("both", 0.6, 0.3)
	if training:
		guide.say("PULSE RESTORED — he's breathing! Outstanding work.")
	ship.set_status("PULSE DETECTED", Color(0.3, 1.0, 0.5))
	await _wait(2.2)
	if phase != Phase.RECOVERY:
		return
	patient.get_up_and_go_to_console()
	player.look_at_point(ship.console_point, 1.5)
	await _wait(2.6)
	if phase != Phase.RECOVERY:
		return
	ship.set_status("ENGINEER AT REACTOR CONTROL…", Color(0.4, 0.95, 1.0))
	patient.working_bob()
	for i in 3:
		fx.sparks(ship.console_point, Vector3(-1, 0.6, 0.2), 70, 0.25, 3.0)
		audio.play_at("sparks", ship.console_point, -4.0, randf_range(0.9, 1.15))
		await _wait(0.6)
	if phase != Phase.RECOVERY:
		return
	_success()


func _success() -> void:
	phase = Phase.SUCCESS
	_timer_running = false
	_spark_loop = false
	tracker.finish("survived")
	audio.stop_loop("alarm", 0.6)
	audio.stop_monitor()
	ship.show_countdown(false)
	ship.set_status("REACTOR STABILIZED — ALL CREW ALIVE", Color(0.3, 1.0, 0.5))
	await ship.power_up_sequence(audio)
	audio.play("success_chime", -2.0)
	if training:
		guide.say("Reactor stable. You saved him — and the ship. Let's review your performance.")
	player.look_at_point(Vector3(0, 1.4, -0.5), 1.2)
	await _wait(2.5)
	_show_dashboard()


func _fail(reason: String) -> void:
	if phase == Phase.FAIL or phase == Phase.SUCCESS or phase == Phase.DASHBOARD:
		return
	phase = Phase.FAIL
	_timer_running = false
	bleed.active = false
	cpr.active = false
	audio.stop_metronome()
	audio.stop_monitor()
	guide.clear_markers()
	tracker.finish("lost", reason)
	if not ship.countdown_label.visible or ship_time_left > 0.0:
		# Patient died before the reactor went: flatline, then the reactor goes anyway.
		audio.stop_loop("flatline", 0.1)
		audio.start_loop("flatline", -12.0)
		patient.set_arrest(true)
		patient.set_bleed(0.0)
		ship.set_status("PATIENT LOST — NO ENGINEER TO REPAIR THE REACTOR", Color(1.0, 0.3, 0.25))
		await _wait(3.0)
	# Core breach sequence
	ship.set_status("CORE BREACH", Color(1.0, 0.2, 0.1))
	ship.core_breach_buildup()
	audio.set_loop_pitch("alarm", 1.35)
	audio.play("rumble_build", 4.0, 0.7)
	player.haptic("both", 0.4, 2.0)
	player.shake(0.02, 2.2)
	for i in 6:
		fx.sparks(Vector3(randf_range(-2.5, 2.5), randf_range(1.5, 2.9), randf_range(-3, 3)), Vector3(0, -1, 0), 60, 0.25, 3.0)
		await _wait(0.33)
	audio.play("explosion_big", 4.0)
	fx.light_burst(Vector3(2.0, 1.5, 0.0), Color(1.0, 0.7, 0.4), 40.0, 1.2, 14.0)
	fx.screen_flash(player.view_camera(), Color(1, 0.95, 0.85), 1.0, 1.4)
	player.haptic("both", 1.0, 1.0)
	player.shake(0.12, 1.2)
	await _wait(0.25)
	var cover = fx.fade_to(player.view_camera(), Color(1.0, 0.97, 0.92), 0.6)
	audio.stop_all_loops()
	await _wait(1.5)
	audio.play("fail_drone", -8.0)
	if cover:
		var m := (cover as MeshInstance3D).material_override as StandardMaterial3D
		create_tween().tween_property(m, "albedo_color", Color(0.0, 0.0, 0.0, 0.92), 1.5)
	await _wait(1.6)
	_show_dashboard()


func _show_dashboard() -> void:
	phase = Phase.DASHBOARD
	_spark_loop = false
	guide.shutdown()
	ship.set_status("")
	var report: Dictionary = tracker.report(bleed, cpr)
	var head: Vector3 = player.head_position()
	var where := Vector3(0.0, clampf(head.y, 1.2, 1.8), head.z - 1.35)
	dashboard.show_report(report, where, head)


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	if _timer_running:
		ship_time_left -= delta
		ship.set_countdown(ship_time_left)
		var whole := int(ceil(ship_time_left))
		if ship_time_left < 15.0 and whole != _last_beep:
			_last_beep = whole
			audio.play("countdown_beep", -8.0)
		if ship_time_left <= 0.0:
			_timer_running = false
			_fail("The reactor breached before the engineer could repair it.")
	if phase == Phase.DASHBOARD and dashboard.restart_pressed(player):
		_restart()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_R:
		_restart()
	elif event.keycode == KEY_K:
		_dev_skip()


func _restart() -> void:
	get_tree().reload_current_scene()


func _dev_skip() -> void:
	## Developer shortcut (K): jump past the current step to test later parts quickly.
	match phase:
		Phase.BLEED:
			bleed.time_pressure = maxf(bleed.time_pressure, bleed.t)
			bleed.time_controlled = bleed.t
			bleed.placement_attempts = maxi(1, bleed.placement_attempts)
			bleed.tq_state = "tight"
			bleed.active = false
			patient.set_bleed(0.0)
			_on_bleeding_controlled()
		Phase.CPR:
			cpr.good_count = cpr.TARGET_GOOD - 1
			cpr.active = false
			_on_cpr_complete()


func _ambient_sparks() -> void:
	## Random electrical sparks from damaged panels while the emergency lasts.
	_spark_loop = true
	var spots := [Vector3(1.0, 2.95, -2.6), Vector3(-2.85, 2.2, 0.5), Vector3(2.85, 2.4, 1.8), Vector3(-1.0, 2.95, 0.0)]
	while _spark_loop and is_inside_tree():
		await _wait(randf_range(1.6, 4.2))
		if not _spark_loop:
			break
		var p: Vector3 = spots[randi() % spots.size()]
		fx.sparks(p, Vector3(randf_range(-0.3, 0.3), -1, randf_range(-0.3, 0.3)), randi_range(40, 90), 0.25, 3.0)
		audio.play_at("sparks", p, -6.0, randf_range(0.85, 1.2))
