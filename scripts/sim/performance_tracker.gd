extends Node
## Turns everything the player did into scores for the performance analytics dashboard.
## Score out of 100:
##   Bleeding control 35  (speed of pressure, speed of tourniquet, placement)
##   CPR quality      50  (time to start, depth, rate, hand position, recoil, compression fraction)
##   Outcome          15  (patient survived)
## Certification passes at 80+.

var training := true
var clock := 0.0
var marks := {}
var outcome := ""
var fail_reason := ""
var running := false


func begin(is_training: bool) -> void:
	training = is_training
	clock = 0.0
	marks.clear()
	running = true


func _process(delta: float) -> void:
	if running:
		clock += delta


func mark(event_name: String) -> void:
	marks[event_name] = clock


func since(event_name: String) -> float:
	return clock - float(marks.get(event_name, clock))


func finish(result: String, reason := "") -> void:
	outcome = result
	fail_reason = reason
	running = false


static func _band(value: float, best: float, worst: float, points: float) -> float:
	## Full points at/under `best`, zero at/over `worst`, linear between (for "lower is better").
	if value < 0.0:
		return 0.0
	return points * clampf((worst - value) / (worst - best), 0.0, 1.0)


func report(bleed, cpr) -> Dictionary:
	var c: Dictionary = cpr.summary()
	var r := {}
	r["mode"] = "TRAINING" if training else "CERTIFICATION"
	r["outcome"] = outcome
	r["reason"] = fail_reason
	r["total_time"] = clock

	# --- Bleeding control (35) ---
	var t_press: float = bleed.time_pressure
	var t_tq: float = bleed.time_controlled
	var attempts: int = bleed.placement_attempts
	r["time_pressure"] = t_press
	r["time_tourniquet"] = t_tq
	r["tq_attempts"] = attempts
	r["tq_error_cm"] = bleed.placement_error_cm
	r["blood_loss_pct"] = bleed.blood_lost_percent()
	var s_bleed := _band(t_press, 5.0, 20.0, 10.0) + _band(t_tq, 25.0, 70.0, 15.0)
	if t_tq >= 0.0:
		s_bleed += maxf(0.0, 10.0 - 4.0 * (attempts - 1))

	# --- CPR (50) ---
	var s_cpr := 0.0
	if c.get("count", 0) > 0:
		r["cpr_count"] = c["count"]
		r["time_to_first"] = c["time_to_first"]
		r["avg_depth_cm"] = c["avg_depth_cm"]
		r["avg_rate"] = c["avg_rate"]
		r["depth_pct"] = c["depth_pct"]
		r["rate_pct"] = c["rate_pct"]
		r["place_pct"] = c["place_pct"]
		r["recoil_pct"] = c["recoil_pct"]
		r["ccf_pct"] = c["ccf_pct"]
		s_cpr += _band(c["time_to_first"], 8.0, 25.0, 8.0)
		s_cpr += 12.0 * c["depth_pct"] / 100.0
		s_cpr += 12.0 * c["rate_pct"] / 100.0
		s_cpr += 8.0 * c["place_pct"] / 100.0
		s_cpr += 5.0 * c["recoil_pct"] / 100.0
		s_cpr += 5.0 * clampf((c["ccf_pct"] - 60.0) / 20.0, 0.0, 1.0)
	else:
		r["cpr_count"] = 0

	# --- Outcome (15) ---
	var s_out := 15.0 if outcome == "survived" else 0.0

	var score := clampf(s_bleed + s_cpr + s_out, 0.0, 100.0)
	r["score_bleed"] = s_bleed
	r["score_cpr"] = s_cpr
	r["score"] = score
	r["grade"] = "A" if score >= 90 else "B" if score >= 80 else "C" if score >= 70 else "D" if score >= 60 else "F"
	r["certified"] = (not training) and score >= 80.0 and outcome == "survived"
	return r
