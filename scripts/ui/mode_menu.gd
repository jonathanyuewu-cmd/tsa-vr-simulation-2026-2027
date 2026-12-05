extends Node3D
## Start screen: title + two holographic buttons. Touch a button with your hand in VR,
## or click it / press 1 or 2 on desktop.

signal mode_chosen(training: bool)

const Mk = preload("res://scripts/util/mk.gd")

var player
var audio
var buttons := {}
var _t := 0.0
var _armed := false


func _ready() -> void:
	position = Vector3(0, 0, 0.0)
	var title := Mk.label(self, "LIFELINE", Vector3(0, 1.88, -0.2), 160, Color(0.45, 0.95, 1.0), 0.0016)
	title.outline_size = 0
	Mk.label(self, "ORBITAL MEDICAL EMERGENCY SIMULATION", Vector3(0, 1.73, -0.2), 40, Color(0.75, 0.85, 0.95), 0.0012)
	Mk.label(self, "High-speed first aid  •  Hemorrhage control  •  CPR", Vector3(0, 1.665, -0.2), 30, Color(0.55, 0.65, 0.75), 0.0012)
	_make_button("training", "TRAINING MODE", "Guided by ARIA, live coaching", Vector3(-0.3, 1.32, 0.22), Color(0.2, 0.85, 1.0))
	_make_button("cert", "CERTIFICATION MODE", "No assistance. Timed. Graded.", Vector3(0.3, 1.32, 0.22), Color(1.0, 0.55, 0.15))
	get_tree().create_timer(0.8).timeout.connect(func() -> void: _armed = true)


func _make_button(key: String, text: String, sub: String, pos: Vector3, color: Color) -> void:
	var b := Node3D.new()
	b.position = pos
	add_child(b)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.16, 0.03)
	var mat := Mk.holo(color, 0.35)
	var mi := Mk.mesh(b, bm, Vector3.ZERO, mat)
	var shape := BoxShape3D.new()
	shape.size = bm.size
	Mk.add_collider(b, shape)
	var edge := Mk.holo(Color.WHITE, 1.0)
	edge.albedo_color = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5, 1.0)
	Mk.box(b, Vector3(0.5, 0.006, 0.032), Vector3(0, 0.08, 0), edge)
	Mk.box(b, Vector3(0.5, 0.006, 0.032), Vector3(0, -0.08, 0), edge)
	Mk.label(b, text, Vector3(0, 0.02, 0.02), 44, Color.WHITE, 0.001)
	Mk.label(b, sub, Vector3(0, -0.035, 0.02), 26, Color(0.85, 0.9, 1.0), 0.001)
	buttons[key] = {"node": b, "mat": mat, "mesh": mi}


func _process(delta: float) -> void:
	_t += delta
	if not visible or player == null:
		return
	for key in buttons:
		var b: Dictionary = buttons[key]
		var node: Node3D = b["node"]
		var hover: bool = player.any_hand_near(node.global_position, 0.16) != ""
		node.scale = node.scale.lerp(Vector3.ONE * (1.08 if hover else 1.0), delta * 12.0)
		(b["mat"] as StandardMaterial3D).albedo_color.a = 0.55 if hover else 0.3 + 0.05 * sin(_t * 3.0)
		if not _armed:
			continue
		var pressed := false
		if player.is_vr:
			pressed = player.any_hand_near(node.global_position, 0.09) != ""
		else:
			pressed = player.any_grip_near(node.global_position, 0.16) != ""
		if pressed:
			_choose(key == "training")
			return


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _armed:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_1:
			_choose(true)
		elif event.keycode == KEY_2:
			_choose(false)


func _choose(training: bool) -> void:
	if not visible:
		return
	if audio:
		audio.play("ui_click", -2.0)
	player.haptic("both", 0.5, 0.08)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.0, 0.01, 1.0), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: visible = false)
	visible_changed_emit(training)


func visible_changed_emit(training: bool) -> void:
	_armed = false
	mode_chosen.emit(training)
