extends Node3D
## Performance analytics dashboard — a holographic panel that unfolds after every run and
## summarizes technical proficiency and response efficiency, with a letter grade and
## CERTIFIED / NOT CERTIFIED verdict in Certification Mode.

const Mk = preload("res://scripts/util/mk.gd")
const FRAME_GLB := "res://assets/models/dashboard_frame.glb"
const PANEL := Vector2(1.75, 1.12)

const GOOD := Color(0.3, 1.0, 0.55)
const OK := Color(1.0, 0.8, 0.2)
const BAD := Color(1.0, 0.3, 0.25)
const CYAN := Color(0.4, 0.92, 1.0)

var audio
var root: Node3D
var restart_button: Node3D


func _ready() -> void:
	visible = false


func show_report(r: Dictionary, where: Vector3, face_toward: Vector3) -> void:
	if root:
		root.queue_free()
	root = Node3D.new()
	add_child(root)
	global_position = where
	var look := Vector3(face_toward.x, where.y, face_toward.z)
	if look.distance_to(where) > 0.01:
		look_at(look, Vector3.UP, true)
	visible = true

	# Backing glass + frame
	var bg := Mk.holo(Color(0.02, 0.06, 0.1), 0.82)
	var q := QuadMesh.new()
	q.size = PANEL
	Mk.mesh(root, q, Vector3.ZERO, bg)
	if ResourceLoader.exists(FRAME_GLB):
		var frame: PackedScene = load(FRAME_GLB)
		root.add_child(frame.instantiate())
	else:
		var edge := Mk.holo(Color.WHITE, 1.0)
		edge.albedo_color = Color(0.5, 2.2, 2.8, 1.0)
		for spec in [[Vector3(PANEL.x, 0.008, 0.008), Vector3(0, PANEL.y / 2, 0)], [Vector3(PANEL.x, 0.008, 0.008), Vector3(0, -PANEL.y / 2, 0)],
				[Vector3(0.008, PANEL.y, 0.008), Vector3(PANEL.x / 2, 0, 0)], [Vector3(0.008, PANEL.y, 0.008), Vector3(-PANEL.x / 2, 0, 0)]]:
			Mk.box(root, spec[0], spec[1], edge)

	# Unfold animation
	root.scale = Vector3(1.0, 0.02, 1.0)
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if audio:
		audio.play("holo_whoosh", -3.0)

	var survived: bool = r["outcome"] == "survived"
	var title := "PERFORMANCE ANALYTICS  //  %s MODE" % r["mode"]
	_text(title, Vector3(-0.8, 0.49, 0.01), 40, CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	_text("PATIENT SURVIVED" if survived else "PATIENT LOST", Vector3(-0.8, 0.41, 0.01), 52, GOOD if survived else BAD, HORIZONTAL_ALIGNMENT_LEFT)
	if not survived and str(r["reason"]) != "":
		_text(str(r["reason"]), Vector3(-0.8, 0.355, 0.01), 26, OK, HORIZONTAL_ALIGNMENT_LEFT)

	var rows: Array = []
	rows.append(["RESPONSE EFFICIENCY", "", -1.0, CYAN])
	rows.append(_row_time("Time to direct pressure", r["time_pressure"], 5.0, 15.0))
	rows.append(_row_time("Time to tourniquet secured", r["time_tourniquet"], 25.0, 60.0))
	rows.append(_row_time("Time to first CPR compression", r.get("time_to_first", -1.0), 8.0, 20.0))
	rows.append(["Blood volume lost", "%d%%" % int(r["blood_loss_pct"]), 1.0 - float(r["blood_loss_pct"]) / 55.0, _col(1.0 - float(r["blood_loss_pct"]) / 55.0)])
	rows.append(["TECHNICAL PROFICIENCY", "", -1.0, CYAN])
	var att: int = r["tq_attempts"]
	rows.append(["Tourniquet placement", ("1st try" if att == 1 else "%d tries" % att) if att > 0 else "—", 1.0 if att == 1 else 0.5 if att == 2 else 0.15, _col(1.0 if att == 1 else 0.5 if att == 2 else 0.15)])
	if int(r["cpr_count"]) > 0:
		var d: float = r["avg_depth_cm"]
		var rate: float = r["avg_rate"]
		rows.append(["Avg compression depth (target 5–6 cm)", "%.1f cm" % d, r["depth_pct"] / 100.0, _col(r["depth_pct"] / 100.0)])
		rows.append(["Avg compression rate (target 100–120)", "%d /min" % int(rate), r["rate_pct"] / 100.0, _col(r["rate_pct"] / 100.0)])
		rows.append(["Hand placement accuracy", "%d%%" % int(r["place_pct"]), r["place_pct"] / 100.0, _col(r["place_pct"] / 100.0)])
		rows.append(["Full chest recoil", "%d%%" % int(r["recoil_pct"]), r["recoil_pct"] / 100.0, _col(r["recoil_pct"] / 100.0)])
		rows.append(["Compression fraction (hands-on time)", "%d%%" % int(r["ccf_pct"]), r["ccf_pct"] / 100.0, _col((r["ccf_pct"] - 60.0) / 30.0)])
	else:
		rows.append(["CPR", "not reached", 0.0, BAD])

	var y := 0.27
	var delay := 0.5
	for row in rows:
		_add_row(row, y, delay)
		y -= 0.058 if float(row[2]) >= 0.0 else 0.066
		delay += 0.12

	# Grade
	var grade: String = r["grade"]
	var gcol := GOOD if grade in ["A", "B"] else OK if grade == "C" else BAD
	var grade_lbl := _text(grade, Vector3(0.62, 0.12, 0.012), 300, gcol)
	var score_lbl := _text("%d / 100" % int(r["score"]), Vector3(0.62, -0.12, 0.012), 56, gcol)
	var verdict := "PRACTICE RUN" if r["mode"] == "TRAINING" else ("CERTIFIED" if r["certified"] else "NOT CERTIFIED")
	var verdict_lbl := _text(verdict, Vector3(0.62, -0.22, 0.012), 44, CYAN if r["mode"] == "TRAINING" else (GOOD if r["certified"] else BAD))
	for l in [grade_lbl, score_lbl, verdict_lbl]:
		l.modulate.a = 0.0
	var gt := create_tween()
	gt.tween_interval(delay + 0.3)
	gt.tween_callback(func() -> void:
		grade_lbl.scale = Vector3.ONE * 2.5
		if audio:
			audio.play("success_chime" if survived else "impact_boom", -6.0 if survived else -14.0, 1.0 if survived else 1.8))
	gt.tween_property(grade_lbl, "modulate:a", 1.0, 0.12)
	gt.parallel().tween_property(grade_lbl, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	gt.tween_property(score_lbl, "modulate:a", 1.0, 0.25)
	gt.tween_property(verdict_lbl, "modulate:a", 1.0, 0.25)

	_text("Total time %s   •   Score: bleeding %d/35  CPR %d/50  outcome %d/15" % [_fmt(r["total_time"]), int(r["score_bleed"]), int(r["score_cpr"]), 15 if survived else 0],
		Vector3(-0.8, -0.5, 0.01), 24, Color(0.6, 0.75, 0.85), HORIZONTAL_ALIGNMENT_LEFT)

	# Restart button (touch it in VR, or press R on desktop)
	restart_button = Node3D.new()
	restart_button.position = Vector3(0.62, -0.4, 0.04)
	root.add_child(restart_button)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.34, 0.09, 0.03)
	var bmat := Mk.holo(Color(0.1, 0.6, 0.8), 0.6)
	Mk.mesh(restart_button, bm, Vector3.ZERO, bmat)
	var shape := BoxShape3D.new()
	shape.size = bm.size
	Mk.add_collider(restart_button, shape)
	_text("RESTART", Vector3(0, 0, 0.02), 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, restart_button)


func _row_time(label: String, value, best: float, worst: float) -> Array:
	var v := float(value)
	if v < 0.0:
		return [label, "—", 0.0, BAD]
	var f := clampf((worst - v) / (worst - best), 0.0, 1.0)
	return [label, _fmt(v), maxf(f, 0.05), _col(f)]


func _col(f: float) -> Color:
	return GOOD if f >= 0.75 else OK if f >= 0.4 else BAD


func _fmt(seconds) -> String:
	var s := float(seconds)
	if s >= 60.0:
		return "%d:%04.1f" % [int(s) / 60, fmod(s, 60.0)]
	return "%.1f s" % s


func _add_row(row: Array, y: float, delay: float) -> void:
	var header := float(row[2]) < 0.0
	var lbl := _text(str(row[0]), Vector3(-0.8, y, 0.01), 32 if header else 25, row[3] if header else Color(0.85, 0.92, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	var nodes: Array[Node3D] = [lbl]
	if not header:
		var val := _text(str(row[1]), Vector3(0.09, y, 0.01), 28, row[3], HORIZONTAL_ALIGNMENT_RIGHT)
		nodes.append(val)
		# progress bar
		var track := Mk.box(root, Vector3(0.26, 0.014, 0.004), Vector3(0.26, y, 0.008), Mk.holo(Color(0.3, 0.4, 0.5), 0.35))
		var fill_mat := Mk.holo(Color.WHITE, 0.95)
		var c: Color = row[3]
		fill_mat.albedo_color = Color(c.r * 1.8, c.g * 1.8, c.b * 1.8, 0.95)
		var fill := Mk.box(root, Vector3(0.26, 0.016, 0.006), Vector3(0.13, y, 0.01), fill_mat)
		var frac := clampf(float(row[2]), 0.0, 1.0)
		fill.scale = Vector3(0.001, 1, 1)
		var bt := create_tween()
		bt.tween_interval(delay)
		bt.tween_property(fill, "scale:x", maxf(frac, 0.001), 0.5).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		bt.parallel().tween_property(fill, "position:x", 0.13 + 0.13 * frac, 0.5).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		nodes.append(track)
	for n in nodes:
		n.visible = false
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_callback(func() -> void:
		for n in nodes:
			n.visible = true
		if audio:
			audio.play("ui_click", -14.0, 1.4))


func _text(text: String, pos: Vector3, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER, parent: Node = null) -> Label3D:
	var l := Mk.label(parent if parent else root, text, pos, size, color, 0.0011)
	l.horizontal_alignment = align
	l.outline_size = 4
	return l


func restart_pressed(player) -> bool:
	if restart_button == null or not visible:
		return false
	var p := restart_button.global_position
	if player.is_vr:
		return player.any_hand_near(p, 0.1) != ""
	return player.any_grip_near(p, 0.12) != ""
