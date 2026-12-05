extends Node3D
## The spaceship medbay: room (placeholder until medbay.glb arrives), space sky, lights,
## emergency alarm rig, hull breach + force-field seal, reactor countdown display.

const Mk = preload("res://scripts/util/mk.gd")
const MEDBAY_GLB := "res://assets/models/medbay.glb"

const W := 6.0   # room width  (X)
const D := 8.0   # room depth  (Z)
const H := 3.0   # room height (Y)

var breach_point := Vector3(3.0, 1.45, -0.9)
var console_point := Vector3(2.65, 1.15, 0.25)
var kit_position := Vector3(0.6, 0.0, 0.55)

var env: Environment
var placeholder_room: Node3D
var normal_lights: Array[Light3D] = []
var alarm_lights: Array[OmniLight3D] = []
var beacon_pivots: Array[Node3D] = []
var strips: Array[MeshInstance3D] = []
var strip_mats: Array[StandardMaterial3D] = []
var screen_mat: StandardMaterial3D
var hull_patch: Node3D
var breach_glow: MeshInstance3D
var force_field: MeshInstance3D
var countdown_label: Label3D
var countdown_title: Label3D
var status_label: Label3D

var _alarm_on := false
var _alarm_speed := 1.0
var _t := 0.0
var _ff_alpha := 0.0


func _ready() -> void:
	_build_environment()
	placeholder_room = Node3D.new()
	placeholder_room.name = "PlaceholderRoom"
	add_child(placeholder_room)
	_build_room()
	_build_lights()
	_build_displays()
	_build_trauma_kit()
	_try_load_blender_room()


# ---------------------------------------------------------------- building

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/space_sky.gdshader")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.48)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.35, 0.4, 0.5)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Distant planet + sun seen through the window / breach.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-25, 140, 0)
	sun.light_energy = 0.35
	sun.light_color = Color(1.0, 0.92, 0.8)
	add_child(sun)
	var planet_mesh := SphereMesh.new()
	planet_mesh.radius = 70.0
	planet_mesh.height = 140.0
	var pm := Mk.emissive(Color(0.15, 0.35, 0.7), 0.6)
	pm.albedo_color = Color(0.2, 0.4, 0.8)
	pm.rim_enabled = true
	pm.rim = 1.0
	pm.rim_tint = 0.2
	pm.disable_fog = true
	Mk.mesh(self, planet_mesh, Vector3(-60, -25, -220), pm)


func _build_room() -> void:
	var r := placeholder_room
	var hull := Mk.mat(Color(0.2, 0.22, 0.26), 0.75, 0.42)
	var panel := Mk.mat(Color(0.74, 0.77, 0.8), 0.1, 0.5)
	var deck := Mk.mat(Color(0.13, 0.14, 0.16), 0.8, 0.55)
	var hazard := Mk.mat(Color(0.95, 0.45, 0.05), 0.1, 0.5)

	# Floor, ceiling (+ a particle collider so sparks bounce off the deck)
	Mk.box(r, Vector3(W, 0.1, D), Vector3(0, -0.05, 0), deck, true)
	var pcol := GPUParticlesCollisionBox3D.new()
	pcol.size = Vector3(W, 0.2, D)
	pcol.position = Vector3(0, -0.1, 0)
	add_child(pcol)
	Mk.box(r, Vector3(W, 0.1, D), Vector3(0, H + 0.05, 0), hull)
	# Floor grating strips + hazard edge around the clear work area
	for gx in [-2.4, 2.4]:
		Mk.box(r, Vector3(0.5, 0.012, D - 0.4), Vector3(gx, 0.006, 0), Mk.mat(Color(0.08, 0.08, 0.09), 0.9, 0.35))
	for z in [-1.6, 1.6]:
		Mk.box(r, Vector3(3.2, 0.006, 0.06), Vector3(0, 0.004, z), hazard)

	# Back wall (−Z) with a big viewport window
	var wz := -D / 2.0
	Mk.box(r, Vector3(W, 1.0, 0.2), Vector3(0, 0.5, wz), panel, true)
	Mk.box(r, Vector3(W, 0.7, 0.2), Vector3(0, 2.65, wz), panel, true)
	Mk.box(r, Vector3(1.5, 1.3, 0.2), Vector3(-2.25, 1.65, wz), panel, true)
	Mk.box(r, Vector3(1.5, 1.3, 0.2), Vector3(2.25, 1.65, wz), panel, true)
	var glass := Mk.holo(Color(0.5, 0.75, 1.0), 0.08)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	glass.metallic_specular = 1.0
	glass.roughness = 0.05
	Mk.box(r, Vector3(3.0, 1.3, 0.02), Vector3(0, 1.65, wz), glass)
	Mk.box(r, Vector3(3.1, 0.08, 0.3), Vector3(0, 1.0, wz + 0.05), hull)
	Mk.box(r, Vector3(3.1, 0.08, 0.3), Vector3(0, 2.3, wz + 0.05), hull)

	# Front wall (+Z) and left wall (−X)
	Mk.box(r, Vector3(W, H, 0.2), Vector3(0, H / 2, D / 2), panel, true)
	Mk.box(r, Vector3(0.2, H, D), Vector3(-W / 2, H / 2, 0), panel, true)
	# Wall ribs for depth
	for z in [-3.0, -1.5, 1.5, 3.0]:
		Mk.box(r, Vector3(0.18, H, 0.22), Vector3(-W / 2 + 0.12, H / 2, z), hull)
		Mk.box(r, Vector3(0.18, H, 0.22), Vector3(W / 2 - 0.12, H / 2, z + 0.75), hull)

	# Right wall (+X) with an opening where the asteroid hits (covered by a hull patch until the breach)
	var x := W / 2.0
	var hz0 := breach_point.z - 0.6
	var hz1 := breach_point.z + 0.6
	var hy0 := breach_point.y - 0.6
	var hy1 := breach_point.y + 0.6
	Mk.box(r, Vector3(0.2, hy0, D), Vector3(x, hy0 / 2, 0), panel, true)
	Mk.box(r, Vector3(0.2, H - hy1, D), Vector3(x, (H + hy1) / 2, 0), panel, true)
	Mk.box(r, Vector3(0.2, hy1 - hy0, hz0 + D / 2), Vector3(x, (hy0 + hy1) / 2, (hz0 - D / 2) / 2), panel, true)
	Mk.box(r, Vector3(0.2, hy1 - hy0, D / 2 - hz1), Vector3(x, (hy0 + hy1) / 2, (hz1 + D / 2) / 2), panel, true)
	hull_patch = Mk.box(self, Vector3(0.18, 1.2, 1.2), Vector3(x, breach_point.y, breach_point.z), Mk.mat(Color(0.7, 0.72, 0.75), 0.3, 0.5))
	# Glowing torn-metal rim, revealed after the breach
	var rim := TorusMesh.new()
	rim.inner_radius = 0.5
	rim.outer_radius = 0.62
	breach_glow = Mk.mesh(self, rim, breach_point + Vector3(-0.05, 0, 0), Mk.emissive(Color(1.0, 0.35, 0.05), 4.0))
	breach_glow.rotation_degrees = Vector3(0, 0, 90)
	breach_glow.visible = false
	# Force field that seals the breach
	var ff_mesh := QuadMesh.new()
	ff_mesh.size = Vector2(1.3, 1.3)
	var ff_mat := Mk.holo(Color(0.3, 0.9, 1.0), 0.0)
	force_field = Mk.mesh(self, ff_mesh, breach_point + Vector3(-0.12, 0, 0), ff_mat)
	force_field.rotation_degrees = Vector3(0, 90, 0)
	force_field.visible = false

	# Reactor console on the +X wall
	Mk.box(r, Vector3(0.6, 1.0, 1.4), Vector3(x - 0.4, 0.5, console_point.z), hull, true)
	Mk.box(r, Vector3(0.5, 0.06, 1.3), Vector3(x - 0.45, 1.02, console_point.z), Mk.mat(Color(0.1, 0.1, 0.12), 0.6, 0.3))
	screen_mat = Mk.emissive(Color(0.1, 0.8, 1.0), 2.5)
	var screen := Mk.box(r, Vector3(0.04, 0.6, 1.1), Vector3(x - 0.12, 1.55, console_point.z), screen_mat)
	screen.rotation_degrees = Vector3(0, 0, 10)

	# Medical bed + cabinets + O2 tanks (background dressing)
	Mk.box(r, Vector3(1.0, 0.6, 2.0), Vector3(-2.3, 0.3, -2.4), panel, true)
	Mk.box(r, Vector3(0.9, 0.12, 1.9), Vector3(-2.3, 0.66, -2.4), Mk.mat(Color(0.2, 0.5, 0.6), 0.0, 0.7))
	for i in 3:
		Mk.box(r, Vector3(0.35, 1.8, 0.6), Vector3(-2.8, 0.9, 1.2 + i * 0.65), panel, true)
		Mk.box(r, Vector3(0.02, 0.05, 0.4), Vector3(-2.62, 1.0, 1.2 + i * 0.65), Mk.emissive(Color(0.1, 0.9, 0.6), 2.0))
	var tank := CylinderMesh.new()
	tank.top_radius = 0.11
	tank.bottom_radius = 0.11
	tank.height = 1.2
	for i in 3:
		Mk.mesh(r, tank, Vector3(-2.75, 0.6, -0.2 + i * 0.26), Mk.mat(Color(0.1, 0.45, 0.25), 0.5, 0.35))

	# Ceiling light strips (each with its own material so they can power up one by one)
	for i in 6:
		var m := Mk.emissive(Color(0.75, 0.9, 1.0), 3.0)
		strip_mats.append(m)
		var s := Mk.box(r, Vector3(0.12, 0.04, 1.0), Vector3(-1.0 if i % 2 == 0 else 1.0, H - 0.03, -2.6 + int(i / 2) * 2.6), m)
		strips.append(s)
	# Cyan accent line along the walls at waist height
	var accent := Mk.emissive(Color(0.0, 0.85, 1.0), 2.0)
	Mk.box(r, Vector3(0.02, 0.03, D - 0.6), Vector3(-W / 2 + 0.11, 1.1, 0), accent)


func _build_lights() -> void:
	for p in [Vector3(-1.0, 2.7, -1.0), Vector3(1.0, 2.7, 1.2)]:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = Color(0.85, 0.92, 1.0)
		l.light_energy = 1.4
		l.omni_range = 7.0
		add_child(l)
		normal_lights.append(l)
	# Soft key light on the patient area so the medical action always reads clearly.
	var key := SpotLight3D.new()
	key.position = Vector3(0.2, 2.9, 0.6)
	key.rotation_degrees = Vector3(-80, 0, 0)
	key.spot_range = 4.0
	key.spot_angle = 40.0
	key.light_energy = 1.2
	key.shadow_enabled = true
	add_child(key)
	normal_lights.append(key)

	for p in [Vector3(-2.2, 2.6, 0.0), Vector3(2.2, 2.6, -2.0)]:
		var a := OmniLight3D.new()
		a.position = p
		a.light_color = Color(1.0, 0.08, 0.05)
		a.light_energy = 0.0
		a.omni_range = 6.0
		add_child(a)
		alarm_lights.append(a)

	# Rotating red beacons on the ceiling
	for p in [Vector3(-1.8, H - 0.12, -2.8), Vector3(1.8, H - 0.12, 2.6)]:
		var pivot := Node3D.new()
		pivot.position = p
		add_child(pivot)
		var housing := SphereMesh.new()
		housing.radius = 0.09
		housing.height = 0.12
		Mk.mesh(pivot, housing, Vector3.ZERO, Mk.emissive(Color(1, 0.1, 0.05), 0.2))
		var spot := SpotLight3D.new()
		spot.rotation_degrees = Vector3(-30, 0, 0)
		spot.light_color = Color(1, 0.12, 0.05)
		spot.light_energy = 0.0
		spot.spot_range = 7.0
		spot.spot_angle = 22.0
		pivot.add_child(spot)
		pivot.visible = true
		beacon_pivots.append(pivot)


func _build_displays() -> void:
	var wz := -D / 2.0 + 0.12
	countdown_title = Mk.label(self, "CORE BREACH IN", Vector3(0, 2.62, wz), 64, Color(1, 0.3, 0.2), 0.002)
	countdown_label = Mk.label(self, "2:00", Vector3(0, 2.42, wz), 120, Color(1, 0.15, 0.1), 0.0025)
	countdown_title.visible = false
	countdown_label.visible = false
	status_label = Mk.label(self, "", Vector3(0, 0.75, wz), 56, Color(0.4, 0.95, 1.0), 0.0018)
	status_label.width = 1600
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_trauma_kit() -> void:
	var kit := Node3D.new()
	kit.name = "TraumaKit"
	kit.position = kit_position
	add_child(kit)
	Mk.box(kit, Vector3(0.5, 0.15, 0.35), Vector3(0, 0.075, 0), Mk.mat(Color(1.0, 0.42, 0.05), 0.05, 0.45), true)
	Mk.box(kit, Vector3(0.52, 0.02, 0.37), Vector3(0, 0.15, 0), Mk.mat(Color(0.05, 0.05, 0.05), 0.0, 0.8))
	Mk.box(kit, Vector3(0.18, 0.005, 0.05), Vector3(0, 0.163, 0), Mk.mat(Color.WHITE))
	Mk.box(kit, Vector3(0.05, 0.005, 0.18), Vector3(0, 0.163, 0), Mk.mat(Color.WHITE))


func _try_load_blender_room() -> void:
	if not ResourceLoader.exists(MEDBAY_GLB):
		return
	var scene: PackedScene = load(MEDBAY_GLB)
	var room := scene.instantiate()
	add_child(room)
	placeholder_room.visible = false
	# Use named empties from the Blender file when they exist.
	var bp := room.find_child("Breach_Point", true, false)
	if bp is Node3D:
		breach_point = (bp as Node3D).global_position
	var cp := room.find_child("Console_Point", true, false)
	if cp is Node3D:
		console_point = (cp as Node3D).global_position
	var intact := room.find_child("Hull_Intact", true, false)
	var breached := room.find_child("Hull_Breached", true, false)
	if intact and breached:
		hull_patch.visible = false
		hull_patch = intact
		breached.visible = false
		breached.set_meta("is_breached_version", true)
		set_meta("breached_node", breached)


# ---------------------------------------------------------------- effects API

func _process(delta: float) -> void:
	_t += delta
	if _alarm_on:
		var pulse := 0.5 + 0.5 * sin(_t * TAU * 0.5 * _alarm_speed)
		for a in alarm_lights:
			a.light_energy = 0.3 + 2.4 * pulse
		for p in beacon_pivots:
			p.rotate_y(delta * 5.5 * _alarm_speed)
	if force_field.visible:
		var m := force_field.material_override as StandardMaterial3D
		m.albedo_color.a = _ff_alpha * (0.8 + 0.2 * sin(_t * 9.0))


func set_normal_lights(on: bool) -> void:
	for l in normal_lights:
		l.light_energy = (1.4 if l is OmniLight3D else 1.2) if on else 0.0
	for m in strip_mats:
		m.emission_energy_multiplier = 3.0 if on else 0.0
	env.ambient_light_energy = 0.55 if on else 0.18
	env.ambient_light_color = Color(0.32, 0.38, 0.48) if on else Color(0.35, 0.12, 0.12)


func set_alarm(on: bool, speed := 1.0) -> void:
	_alarm_on = on
	_alarm_speed = speed
	for p in beacon_pivots:
		var spot := p.get_child(1) as SpotLight3D
		spot.light_energy = 6.0 if on else 0.0
		var housing := p.get_child(0) as MeshInstance3D
		(housing.material_override as StandardMaterial3D).emission_energy_multiplier = 6.0 if on else 0.2
	if not on:
		for a in alarm_lights:
			a.light_energy = 0.0
	screen_mat.emission = Color(1.0, 0.15, 0.1) if on else Color(0.1, 0.8, 1.0)


func flicker(duration: float) -> void:
	var end := Time.get_ticks_msec() + int(duration * 1000.0)
	while Time.get_ticks_msec() < end:
		var on := randf() > 0.45
		for l in normal_lights:
			l.light_energy = randf_range(0.6, 1.6) if on else 0.05
		for m in strip_mats:
			m.emission_energy_multiplier = randf_range(1.5, 4.0) if on else 0.1
		await get_tree().create_timer(randf_range(0.03, 0.14)).timeout
	set_normal_lights(true)


func breach() -> void:
	hull_patch.visible = false
	if has_meta("breached_node"):
		(get_meta("breached_node") as Node3D).visible = true
	breach_glow.visible = true
	var m := breach_glow.material_override as StandardMaterial3D
	var tw := create_tween()
	tw.tween_property(m, "emission_energy_multiplier", 1.2, 6.0).from(9.0)
	var tw2 := create_tween()
	tw2.tween_property(env, "fog_density", 0.035, 1.5)


func seal_breach() -> void:
	force_field.visible = true
	_ff_alpha = 0.0
	force_field.scale = Vector3(0.05, 0.05, 0.05)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(force_field, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_ff_alpha", 0.4, 0.3)


func show_countdown(on: bool) -> void:
	countdown_label.visible = on
	countdown_title.visible = on


func set_countdown(seconds_left: float) -> void:
	var s := maxi(0, int(ceil(seconds_left)))
	countdown_label.text = "%d:%02d" % [s / 60, s % 60]
	var urgent := seconds_left < 15.0
	countdown_label.modulate = Color(1, 0.15, 0.1) if not urgent or int(_t * 4.0) % 2 == 0 else Color(1, 0.9, 0.9)


func set_status(text: String, color := Color(0.4, 0.95, 1.0)) -> void:
	status_label.text = text
	status_label.modulate = color


func power_up_sequence(audio) -> void:
	set_alarm(false)
	for m in strip_mats:
		m.emission_energy_multiplier = 0.0
	for l in normal_lights:
		l.light_energy = 0.0
	if audio:
		audio.play("power_up", -2.0)
	for i in strip_mats.size():
		await get_tree().create_timer(0.22).timeout
		strip_mats[i].emission_energy_multiplier = 3.0
		if audio:
			audio.play("light_on", -8.0, randf_range(0.9, 1.1))
	set_normal_lights(true)
	var tw := create_tween()
	tw.tween_property(env, "fog_density", 0.004, 3.0)


func core_breach_buildup() -> void:
	set_alarm(true, 2.2)
	var tw := create_tween()
	tw.tween_property(env, "ambient_light_energy", 1.4, 2.0)
	tw.parallel().tween_property(env, "ambient_light_color", Color(1.0, 0.35, 0.15), 2.0)
