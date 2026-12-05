extends Node3D
## ARIA — the ship's holographic medical AI. Training Mode only: talks you through each step,
## shows glowing target markers (where to press, where the tourniquet goes, where to put your
## hands for CPR) and gives live CPR coaching. In Certification Mode she's knocked offline by
## the impact, so the player gets no help.

const Mk = preload("res://scripts/util/mk.gd")
const DRONE_GLB := "res://assets/models/aria_drone.glb"
const HOME := Vector3(-0.75, 1.45, -0.35)

var audio
var player
var drone: Node3D
var eye_mat: StandardMaterial3D
var ring: MeshInstance3D
var speech: Label3D
var coach: Label3D
var markers := {}
var online := true
var _t := 0.0
var _say_tween: Tween
var _coach_tween: Tween
var _coach_anchor: Node3D


func _ready() -> void:
	drone = Node3D.new()
	drone.position = HOME
	add_child(drone)
	if ResourceLoader.exists(DRONE_GLB):
		var scene: PackedScene = load(DRONE_GLB)
		drone.add_child(scene.instantiate())
	else:
		var shell := SphereMesh.new()
		shell.radius = 0.09
		shell.height = 0.18
		Mk.mesh(drone, shell, Vector3.ZERO, Mk.mat(Color(0.92, 0.94, 0.97), 0.3, 0.25))
		var eye := SphereMesh.new()
		eye.radius = 0.035
		eye.height = 0.07
		eye_mat = Mk.emissive(Color(0.2, 0.9, 1.0), 5.0)
		Mk.mesh(drone, eye, Vector3(0, 0, 0.07), eye_mat)
		var torus := TorusMesh.new()
		torus.inner_radius = 0.13
		torus.outer_radius = 0.14
		ring = Mk.mesh(drone, torus, Vector3.ZERO, Mk.emissive(Color(0.2, 0.9, 1.0), 4.0, true))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 0.9, 1.0)
	glow.light_energy = 0.6
	glow.omni_range = 1.2
	drone.add_child(glow)

	speech = Mk.label(self, "", HOME + Vector3(0.0, -0.22, 0.0), 40, Color(0.55, 0.95, 1.0), 0.0011)
	speech.width = 900
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech.no_depth_test = true

	coach = Mk.label(self, "", Vector3.ZERO, 64, Color(0.3, 1.0, 0.5), 0.0012)
	coach.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	coach.no_depth_test = true
	coach.modulate.a = 0.0
	visible = false


func _process(delta: float) -> void:
	_t += delta
	if not visible:
		return
	drone.position = HOME + Vector3(0, sin(_t * 1.6) * 0.03, 0)
	if player:
		drone.look_at(player.head_position(), Vector3.UP, true)
	if ring:
		ring.rotation = Vector3(sin(_t * 0.7) * 0.6, _t * 1.5, 0)
	for key in markers:
		var m: Dictionary = markers[key]
		var node: MeshInstance3D = m["node"]
		var target: Node3D = m["target"]
		if is_instance_valid(target):
			node.global_position = target.global_position + Vector3(0, 0.01, 0)
		node.scale = Vector3.ONE * (1.0 + 0.18 * sin(_t * 5.0))
	if _coach_anchor and is_instance_valid(_coach_anchor):
		coach.global_position = _coach_anchor.global_position + Vector3(0, 0.35, 0.15)


func appear() -> void:
	online = true
	visible = true
	drone.scale = Vector3.ONE * 0.01
	create_tween().tween_property(drone, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if audio:
		audio.play("seal", -10.0, 1.6)


func say(text: String) -> void:
	if not online:
		return
	visible = true
	if audio:
		audio.play("aria_blip", -4.0)
	if eye_mat:
		var pulse := create_tween()
		pulse.tween_property(eye_mat, "emission_energy_multiplier", 10.0, 0.08)
		pulse.tween_property(eye_mat, "emission_energy_multiplier", 5.0, 0.3)
	if _say_tween:
		_say_tween.kill()
	_say_tween = create_tween()
	_say_tween.tween_method(func(n: int) -> void: speech.text = text.substr(0, n), 0, text.length(), text.length() * 0.018)


func coach_feedback(text: String, kind: String, anchor: Node3D) -> void:
	if not online:
		return
	_coach_anchor = anchor
	coach.text = text
	coach.modulate = Color(0.3, 1.0, 0.5) if kind == "good" else Color(1.0, 0.7, 0.15)
	coach.scale = Vector3.ONE * 1.25
	if _coach_tween:
		_coach_tween.kill()
	_coach_tween = create_tween().set_parallel(true)
	_coach_tween.tween_property(coach, "scale", Vector3.ONE, 0.15)
	_coach_tween.tween_property(coach, "modulate:a", 0.0, 0.6).set_delay(0.9)


func show_marker(key: String, target: Node3D, color := Color(0.2, 0.95, 1.0), radius := 0.09) -> void:
	if not online:
		return
	hide_marker(key)
	var t := TorusMesh.new()
	t.inner_radius = radius
	t.outer_radius = radius + 0.012
	var mat := Mk.holo(Color.WHITE, 0.9)
	mat.albedo_color = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5, 0.9)
	mat.no_depth_test = true
	var mi := Mk.mesh(self, t, Vector3.ZERO, mat)
	mi.top_level = true
	markers[key] = {"node": mi, "target": target}


func hide_marker(key: String) -> void:
	if markers.has(key):
		(markers[key]["node"] as Node).queue_free()
		markers.erase(key)


func clear_markers() -> void:
	for key in markers.keys():
		hide_marker(key)


func glitch_offline() -> void:
	## The asteroid knocks ARIA out (Certification Mode = no assistance).
	clear_markers()
	speech.text = ""
	if audio:
		audio.play("glitch", -2.0)
	for i in 8:
		drone.position = HOME + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), 0)
		drone.visible = i % 2 == 0
		await get_tree().create_timer(0.07).timeout
	online = false
	visible = true
	drone.visible = false
	coach.text = ""
	speech.modulate = Color(1, 0.25, 0.2)
	speech.text = "ARIA OFFLINE — MEDICAL ASSIST UNAVAILABLE"
	await get_tree().create_timer(3.5).timeout
	speech.text = ""


func shutdown() -> void:
	clear_markers()
	visible = false
