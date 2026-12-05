extends Node3D
## The ship's engineer (the patient). Until engineer.glb arrives from Blender this is a
## mannequin built from primitives. The body pivot sits at the feet; local +Y runs up the
## body and the chest faces local +X. Lying down = rotate the pivot +90° around Z
## (head ends up toward −X, chest facing the ceiling).
##
## Key points the medical systems use (children of the body, so they follow every pose):
##   cpr_point    – chest surface, lower half of the sternum
##   wound_point  – front of the right mid-thigh (where the debris hit)
##   tq_zone      – 2–3 inches (≈6.5 cm) above the wound, toward the hip

const Mk = preload("res://scripts/util/mk.gd")

const STANDING_FEET := Vector3(2.15, 0.0, 0.25)
const LYING_FEET := Vector3(0.9, 0.12, 0.0)
const WOUND_Y := 0.60      # local height of the wound on the thigh
const KNEE_Y := 0.46
const HIP_Y := 0.88
const IDEAL_TQ_Y := WOUND_Y + 0.065

var body: Node3D
var torso: MeshInstance3D
var head: MeshInstance3D
var cpr_point: Node3D
var wound_point: Node3D
var tq_zone: Node3D
var wound_mesh: MeshInstance3D
var blood: GPUParticles3D
var pool: MeshInstance3D
var skin_mat: StandardMaterial3D

var lying := false
var in_arrest := false
var conscious := true
var _t := 0.0
var _torso_base := Vector3.ZERO
var _compress := 0.0
var _bleed := 0.0

const SKIN := Color(0.78, 0.6, 0.48)
const SKIN_ARREST := Color(0.62, 0.62, 0.68)


func _ready() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	_build_mannequin()
	_build_blood()
	stand_at_console()


func _build_mannequin() -> void:
	var suit := Mk.mat(Color(0.92, 0.42, 0.08), 0.0, 0.75)
	var suit_dark := Mk.mat(Color(0.12, 0.12, 0.14), 0.1, 0.7)
	skin_mat = Mk.mat(SKIN, 0.0, 0.6)

	for z in [-0.1, 0.1]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.075
		leg.height = 0.9
		Mk.mesh(body, leg, Vector3(0, 0.45, z), suit)
		var boot := BoxMesh.new()
		boot.size = Vector3(0.26, 0.1, 0.11)
		Mk.mesh(body, boot, Vector3(0.05, 0.05, z), suit_dark)
	var hips := BoxMesh.new()
	hips.size = Vector3(0.2, 0.2, 0.36)
	Mk.mesh(body, hips, Vector3(0, 0.95, 0), suit_dark)
	var torso_mesh := BoxMesh.new()
	torso_mesh.size = Vector3(0.24, 0.56, 0.42)
	torso = Mk.mesh(body, torso_mesh, Vector3(0, 1.32, 0), suit)
	_torso_base = torso.position
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.245, 0.05, 0.425)
	Mk.mesh(torso, stripe, Vector3(0, 0.12, 0), Mk.emissive(Color(1.0, 0.9, 0.3), 0.6))
	for z in [-0.27, 0.27]:
		var arm := CapsuleMesh.new()
		arm.radius = 0.055
		arm.height = 0.68
		Mk.mesh(body, arm, Vector3(0, 1.26, z), suit)
	var neck := CylinderMesh.new()
	neck.top_radius = 0.05
	neck.bottom_radius = 0.055
	neck.height = 0.1
	Mk.mesh(body, neck, Vector3(0, 1.64, 0), skin_mat)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.11
	head_mesh.height = 0.24
	head = Mk.mesh(body, head_mesh, Vector3(0.01, 1.76, 0), skin_mat)
	var hair := SphereMesh.new()
	hair.radius = 0.113
	hair.height = 0.13
	Mk.mesh(head, hair, Vector3(-0.015, 0.05, 0), Mk.mat(Color(0.1, 0.07, 0.05), 0, 0.9))

	# Colliders so the desktop mouse-ray (and later physics props) can hit the body.
	var col := StaticBody3D.new()
	body.add_child(col)
	for spec in [[Vector3(0.24, 0.56, 0.42), Vector3(0, 1.32, 0)], [Vector3(0.2, 0.9, 0.36), Vector3(0, 0.45, 0)],
			[Vector3(0.24, 0.24, 0.24), Vector3(0, 1.76, 0)]]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = spec[0]
		cs.shape = shape
		cs.position = spec[1]
		col.add_child(cs)

	# Medical reference points
	cpr_point = Node3D.new()
	cpr_point.name = "CPR_Point"
	cpr_point.position = Vector3(0.12, 1.24, 0.0)
	body.add_child(cpr_point)
	wound_point = Node3D.new()
	wound_point.name = "Wound_Point"
	wound_point.position = Vector3(0.075, WOUND_Y, 0.1)
	body.add_child(wound_point)
	tq_zone = Node3D.new()
	tq_zone.name = "Tourniquet_Zone"
	tq_zone.position = Vector3(0.075, IDEAL_TQ_Y, 0.1)
	body.add_child(tq_zone)

	# The wound: torn suit + blood stain, hidden until the impact
	var wm := SphereMesh.new()
	wm.radius = 0.06
	wm.height = 0.05
	var wmat := Mk.mat(Color(0.35, 0.01, 0.02), 0.0, 0.15)
	wmat.metallic_specular = 0.9
	wound_mesh = Mk.mesh(wound_point, wm, Vector3(0.0, 0.0, 0.0), wmat)
	wound_mesh.scale = Vector3(0.5, 1.4, 1.0)
	wound_mesh.visible = false


func _build_blood() -> void:
	blood = GPUParticles3D.new()
	blood.amount = 70
	blood.lifetime = 0.8
	blood.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(1, 0, 0)  # out of the front of the thigh (local +X)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	blood.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.012
	drop.radial_segments = 6
	drop.rings = 3
	var dm := Mk.mat(Color(0.42, 0.015, 0.025), 0.0, 0.15)
	dm.metallic_specular = 0.9
	drop.material = dm
	blood.draw_pass_1 = drop
	blood.emitting = false
	wound_point.add_child(blood)

	var pool_mesh := CylinderMesh.new()
	pool_mesh.top_radius = 1.0
	pool_mesh.bottom_radius = 1.0
	pool_mesh.height = 0.002
	pool_mesh.radial_segments = 24
	var pmat := Mk.mat(Color(0.3, 0.0, 0.01), 0.1, 0.08)
	pmat.metallic_specular = 1.0
	pool = Mk.mesh(self, pool_mesh, Vector3(0.32, 0.003, 0.2), pmat)
	pool.scale = Vector3(0.001, 1, 0.001)
	pool.visible = false


func _process(delta: float) -> void:
	_t += delta
	# Breathing (stops during cardiac arrest)
	var breath := 0.0
	if not in_arrest:
		var rate := 0.45 if conscious else 0.3
		if lying and not in_arrest and conscious:
			rate = 0.75  # fast, shallow breathing from shock/blood loss
		breath = sin(_t * TAU * rate) * 0.008
	torso.position = _torso_base + Vector3(breath - _compress * 0.8, 0, 0)
	# Arterial bleeding pulses with the heartbeat
	if _bleed > 0.01:
		blood.emitting = true
		var pulse := 0.55 + 0.45 * maxf(0.0, sin(_t * TAU * 2.1))
		blood.amount_ratio = clampf(_bleed * pulse, 0.05, 1.0)
	else:
		blood.emitting = false


# ---------------------------------------------------------------- poses / story beats

func stand_at_console() -> void:
	lying = false
	in_arrest = false
	conscious = true
	body.position = STANDING_FEET
	body.rotation = Vector3.ZERO
	skin_mat.albedo_color = SKIN
	wound_mesh.visible = false
	pool.visible = false
	_bleed = 0.0


func fall() -> void:
	## Thrown backward by the blast and lands on his back.
	lying = true
	wound_mesh.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(body, "position", LYING_FEET, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "rotation:z", deg_to_rad(90.0), 0.75).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func set_bleed(intensity: float) -> void:
	_bleed = intensity


func set_blood_lost(percent: float) -> void:
	pool.visible = percent > 0.5
	var r := clampf(0.04 + percent * 0.012, 0.0, 0.55)
	pool.scale = Vector3(r, 1, r * 0.8)


func set_chest_compression(depth: float) -> void:
	_compress = clampf(depth, 0.0, 0.07)


func set_arrest(on: bool) -> void:
	in_arrest = on
	conscious = not on
	var tw := create_tween()
	tw.tween_property(skin_mat, "albedo_color", SKIN_ARREST if on else SKIN, 2.5 if on else 1.2)
	if on:
		# Head rolls slightly to the side when unresponsive
		create_tween().tween_property(head, "rotation:x", 0.35, 0.8)


func revive() -> void:
	set_arrest(false)
	_compress = 0.0
	create_tween().tween_property(head, "rotation:x", 0.0, 0.4)
	# Gasp: chest heaves
	var tw := create_tween()
	tw.tween_property(torso, "scale", Vector3(1.15, 1.0, 1.05), 0.2)
	tw.tween_property(torso, "scale", Vector3.ONE, 0.5)


func get_up_and_go_to_console() -> void:
	var tw := create_tween()
	tw.tween_property(body, "rotation:z", deg_to_rad(35.0), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "rotation:z", 0.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(body, "position", Vector3(LYING_FEET.x + 0.3, 0.0, 0.0), 0.7)
	tw.tween_property(body, "position", STANDING_FEET, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: lying = false)


func working_bob() -> void:
	var tw := create_tween().set_loops(4)
	tw.tween_property(body, "rotation:z", deg_to_rad(-6.0), 0.25)
	tw.tween_property(body, "rotation:z", 0.0, 0.25)


func local_on_body(world_pos: Vector3) -> Vector3:
	return body.to_local(world_pos)
