extends Node
## Hands-only CPR detection from the two VR controllers (or the desktop Space key).
## Each compression is measured for:
##   depth      – target 5–6 cm (2–2.4 in)            [AHA adult guideline]
##   rate       – target 100–120 compressions/minute
##   placement  – hands on the center of the chest, lower half of the sternum
##   recoil     – letting the chest come all the way back up between pushes
##   pauses     – hands-off time (compression fraction)
## After enough good-quality compressions the patient regains a pulse.

signal compression(data: Dictionary)
signal feedback(text: String, kind: String)
signal cpr_complete

const TARGET_GOOD := 40
const RATE_MIN := 100.0
const RATE_MAX := 120.0
const DEPTH_MIN := 0.05
const DEPTH_MAX := 0.06
const DEPTH_TOL := 0.006        # a little forgiveness for controller tracking noise
const ZONE_RADIUS := 0.14
const PLACE_OK := 0.06
const MOVE_THRESH := 0.012

var player
var patient
var audio

var active := false
var phase_time := 0.0
var engaged := false
var compressions: Array[Dictionary] = []
var good_count := 0
var first_compression_time := -1.0
var hands_off_time := 0.0
var cpr_active_time := 0.0

var _state := 0             # 0 = moving up / resting, 1 = pushing down
var _peak := 0.0
var _trough := 0.0
var _top_ref := -1.0
var _last_time := -1.0
var _intervals: Array[float] = []
var _since_last := 0.0


func begin() -> void:
	active = true
	phase_time = 0.0
	compressions.clear()
	good_count = 0
	first_compression_time = -1.0
	hands_off_time = 0.0
	cpr_active_time = 0.0
	_state = 0
	_top_ref = -1.0
	_last_time = -1.0
	_intervals.clear()


func _physics_process(delta: float) -> void:
	if not active:
		return
	phase_time += delta
	if first_compression_time >= 0.0:
		cpr_active_time += delta
	var l: Vector3 = player.hand_position("left")
	var r: Vector3 = player.hand_position("right")
	var mid := (l + r) * 0.5
	var cp: Vector3 = patient.cpr_point.global_position
	var horiz := Vector2(mid.x - cp.x, mid.z - cp.z).length()
	var together := l.distance_to(r) < 0.18
	engaged = horiz < ZONE_RADIUS and together and mid.y < cp.y + 0.32 and mid.y > cp.y - 0.15

	_since_last += delta
	if first_compression_time >= 0.0 and _since_last > 1.5:
		hands_off_time += delta

	if not engaged:
		_state = 0
		_peak = mid.y
		patient.set_chest_compression(0.0)
		return

	var y := mid.y
	if _state == 0:
		_peak = maxf(_peak, y)
		if _peak - y > MOVE_THRESH:
			_state = 1
			_trough = y
	else:
		_trough = minf(_trough, y)
		if y - _trough > MOVE_THRESH:
			_register(_peak - _trough, horiz)
			_state = 0
			_peak = y
	patient.set_chest_compression(maxf(0.0, _peak - y) if _state == 1 else 0.0)


func _register(depth: float, horiz: float) -> void:
	var now := phase_time
	if _last_time >= 0.0:
		var iv := now - _last_time
		if iv < 1.5:
			_intervals.append(iv)
			if _intervals.size() > 5:
				_intervals.pop_front()
		else:
			_intervals.clear()
	_last_time = now
	_since_last = 0.0
	if first_compression_time < 0.0:
		first_compression_time = now

	var rate := 0.0
	if _intervals.size() >= 2:
		var total := 0.0
		for iv in _intervals:
			total += iv
		rate = 60.0 / (total / _intervals.size())

	# Recoil: did the hands come back up to (near) the resting height before this push?
	var recoil_ok := true
	if _top_ref < 0.0:
		_top_ref = _peak
	else:
		recoil_ok = _peak >= _top_ref - 0.012
		_top_ref = _peak if _peak > _top_ref else lerpf(_top_ref, _peak, 0.25)

	var depth_ok := depth >= DEPTH_MIN - DEPTH_TOL and depth <= DEPTH_MAX + DEPTH_TOL
	var rate_known := rate > 0.0
	var rate_ok := not rate_known or (rate >= RATE_MIN - 4.0 and rate <= RATE_MAX + 4.0)
	var place_ok := horiz < PLACE_OK
	var good := depth_ok and rate_ok and place_ok and recoil_ok
	if good:
		good_count += 1

	var data := {
		"time": now, "depth_cm": depth * 100.0, "rate": rate, "placement_cm": horiz * 100.0,
		"depth_ok": depth_ok, "rate_ok": rate_ok and rate_known, "rate_known": rate_known,
		"place_ok": place_ok, "recoil_ok": recoil_ok, "good": good,
	}
	compressions.append(data)
	compression.emit(data)

	player.haptic("both", 0.65 if good else 0.3, 0.05)
	if audio:
		audio.play("compress_thump", -8.0 if good else -12.0, 1.0 + randf_range(-0.05, 0.05))

	# One piece of feedback at a time, most important first.
	if not place_ok:
		feedback.emit("Move your hands to the CENTER of the chest", "place")
	elif depth < DEPTH_MIN - DEPTH_TOL:
		feedback.emit("Push HARDER — about 2 inches deep", "depth")
	elif depth > DEPTH_MAX + DEPTH_TOL:
		feedback.emit("Too deep — ease off slightly", "depth")
	elif rate_known and rate < RATE_MIN - 4.0:
		feedback.emit("FASTER — follow the beat (%d/min)" % int(rate), "rate")
	elif rate_known and rate > RATE_MAX + 4.0:
		feedback.emit("Slow down a little (%d/min)" % int(rate), "rate")
	elif not recoil_ok:
		feedback.emit("Let the chest rise fully between pushes", "recoil")
	else:
		feedback.emit("GOOD  %d / %d" % [good_count, TARGET_GOOD], "good")

	if good_count >= TARGET_GOOD:
		active = false
		patient.set_chest_compression(0.0)
		cpr_complete.emit()


# ---------------------------------------------------------------- summary for the dashboard

func summary() -> Dictionary:
	var n := compressions.size()
	if n == 0:
		return {"count": 0}
	var depth_sum := 0.0
	var rate_sum := 0.0
	var rate_n := 0
	var depth_ok := 0
	var rate_ok := 0
	var place_ok := 0
	var recoil_ok := 0
	var place_sum := 0.0
	for c in compressions:
		depth_sum += c["depth_cm"]
		place_sum += c["placement_cm"]
		if c["rate_known"]:
			rate_sum += c["rate"]
			rate_n += 1
			if c["rate_ok"]:
				rate_ok += 1
		if c["depth_ok"]:
			depth_ok += 1
		if c["place_ok"]:
			place_ok += 1
		if c["recoil_ok"]:
			recoil_ok += 1
	var total_time := maxf(0.001, cpr_active_time)
	return {
		"count": n,
		"good": good_count,
		"avg_depth_cm": depth_sum / n,
		"avg_rate": rate_sum / maxi(1, rate_n),
		"depth_pct": 100.0 * depth_ok / n,
		"rate_pct": 100.0 * rate_ok / maxi(1, rate_n),
		"place_pct": 100.0 * place_ok / n,
		"recoil_pct": 100.0 * recoil_ok / n,
		"avg_place_err_cm": place_sum / n,
		"hands_off_s": hands_off_time,
		"ccf_pct": clampf(100.0 * (1.0 - hands_off_time / total_time), 0.0, 100.0),
		"time_to_first": first_compression_time,
	}
