extends Node3D
## Visual effects library: sparks, smoke, fireball, shockwave, light bursts, debris,
## air rushing out of the breach, screen flash/fade. Everything is built from cheap
## GPU particles + unshaded emissive meshes + glow, so it looks big but runs on a laptop.

const Mk = preload("res://scripts/util/mk.gd")


func _free_later(node: Node, seconds: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free())


# ---------------------------------------------------------------- particles

func sparks(pos: Vector3, dir: Vector3, amount := 90, duration := 0.3, speed := 4.5, with_light := true) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = duration <= 0.35
	p.explosiveness = 0.9 if p.one_shot else 0.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir.normalized()
	pm.spread = 50.0
	pm.initial_velocity_min = speed * 0.35
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.8, 0)
	pm.damping_min = 0.3
	pm.damping_max = 1.2
	pm.particle_flag_align_y = true
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.color_ramp = Mk.ramp([Color(1, 1, 0.85, 1), Color(1, 0.6, 0.15, 1), Color(1, 0.25, 0.05, 0)])
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_bounce = 0.35
	pm.collision_friction = 0.2
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.004, 0.045, 0.004)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(3.0, 2.0, 1.0)  # >1 = HDR, blooms with glow
	m.material = mat
	p.draw_pass_1 = m
	add_child(p)
	p.global_position = pos
	p.emitting = true
	if not p.one_shot:
		get_tree().create_timer(duration).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.emitting = false)
	_free_later(p, duration + 1.5)
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.25)
		l.omni_range = 3.0
		add_child(l)
		l.global_position = pos + dir.normalized() * 0.15
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: l.light_energy = randf_range(0.4, 3.5) * v, 1.0, 0.0, duration + 0.25)
		tw.tween_callback(l.queue_free)


func smoke(pos: Vector3, duration := 8.0, amount := 36, color := Color(0.22, 0.22, 0.25), rise := 0.18, size := 0.9) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 4.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0, rise, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.5
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -20.0
	pm.angular_velocity_max = 20.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	pm.scale_curve = Mk.curve([Vector2(0, 0.35), Vector2(1, 1.0)])
	pm.color_ramp = Mk.ramp([Color(color, 0.0), Color(color, 0.55), Color(color, 0.35), Color(color, 0.0)])
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = Mk.radial_texture()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	q.material = mat
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = pos
	p.emitting = true
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(func() -> void:
			if is_instance_valid(p):
				p.emitting = false)
		_free_later(p, duration + 4.5)
	return p


func air_rush(target: Vector3, duration := 2.5) -> void:
	## Dust and small bits get sucked toward the hull breach.
	var p := GPUParticles3D.new()
	p.amount = 140
	p.lifetime = 0.9
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.8, 1.0, 2.5)
	var dir := (target - Vector3(0.5, 1.2, 0)).normalized()
	pm.direction = dir
	pm.spread = 12.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	pm.color_ramp = Mk.ramp([Color(0.8, 0.85, 0.9, 0.0), Color(0.8, 0.85, 0.9, 0.5), Color(0.8, 0.85, 0.9, 0.0)])
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.003, 0.08, 0.003)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.draw_pass_1 = m
	add_child(p)
	p.global_position = Vector3(0.5, 1.2, 0.0)
	p.emitting = true
	get_tree().create_timer(duration).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	_free_later(p, duration + 1.5)


# ---------------------------------------------------------------- big moments

func fireball(pos: Vector3, max_size := 1.4) -> void:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	var mat := Mk.holo(Color.WHITE, 1.0)
	mat.albedo_color = Color(5.0, 2.6, 0.8, 1.0)  # HDR so it blooms
	var ball := Mk.mesh(self, s, Vector3.ZERO, mat)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 0.1
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * max_size, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color", Color(1.2, 0.2, 0.03, 0.0), 0.5).set_delay(0.05)
	tw.chain().tween_callback(ball.queue_free)


func shockwave(pos: Vector3, axis := Vector3.RIGHT, color := Color(0.6, 0.85, 1.0)) -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.92
	t.outer_radius = 1.0
	t.rings = 32
	var mat := Mk.holo(Color.WHITE, 1.0)
	mat.albedo_color = Color(color.r * 4.0, color.g * 4.0, color.b * 4.0, 1.0)
	var ring := Mk.mesh(self, t, Vector3.ZERO, mat)
	ring.global_position = pos
	# Torus axis is +Y by default; point it along `axis`.
	ring.basis = Basis(Quaternion(Vector3.UP, axis.normalized()))
	ring.scale = Vector3.ONE * 0.1
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(4.5, 0.6, 4.5), 0.55).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
	tw.chain().tween_callback(ring.queue_free)


func light_burst(pos: Vector3, color := Color(1.0, 0.55, 0.2), energy := 16.0, duration := 0.7, light_range := 9.0) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = light_range
	l.light_energy = energy
	add_child(l)
	l.global_position = pos
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


func debris(pos: Vector3, dir: Vector3, count := 9, audio = null) -> void:
	var rock := Mk.mat(Color(0.25, 0.22, 0.2), 0.1, 0.9)
	var hot := Mk.emissive(Color(1.0, 0.35, 0.05), 3.0)
	var metal := Mk.mat(Color(0.6, 0.62, 0.66), 0.85, 0.35)
	for i in count:
		var b := RigidBody3D.new()
		var size := randf_range(0.06, 0.18)
		var mi := MeshInstance3D.new()
		if i % 3 == 2:
			var bm := BoxMesh.new()
			bm.size = Vector3(size * 1.8, 0.01, size)
			mi.mesh = bm
			mi.material_override = metal
		else:
			var sm := SphereMesh.new()
			sm.radius = size * 0.5
			sm.height = size
			sm.radial_segments = 5
			sm.rings = 3
			mi.mesh = sm
			mi.material_override = hot if i % 4 == 0 else rock
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = size * 0.45
		cs.shape = shape
		b.add_child(cs)
		b.mass = 2.0
		b.contact_monitor = true
		b.max_contacts_reported = 1
		add_child(b)
		b.global_position = pos + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.3, 0.3))
		var d := (dir.normalized() + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.45), randf_range(-0.5, 0.5))).normalized()
		b.apply_central_impulse(d * randf_range(5.0, 12.0) * b.mass)
		b.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
		if audio:
			var cb := func(_n: Node) -> void:
				if b.linear_velocity.length() > 1.5:
					audio.play_at("debris_hit", b.global_position, -14.0, randf_range(0.8, 1.3))
			b.body_entered.connect(cb)
		if i % 4 == 0:
			var trail := smoke(Vector3.ZERO, 2.5, 18, Color(0.15, 0.13, 0.12), 0.05, 0.35)
			trail.reparent(b, false)
			trail.position = Vector3.ZERO


func screen_flash(cam: Camera3D, color := Color(1, 0.95, 0.85), strength := 0.9, duration := 0.4) -> void:
	_cover(cam, color, strength, 0.0, duration, true)


func fade_to(cam: Camera3D, color: Color, duration: float) -> MeshInstance3D:
	return _cover(cam, color, 0.0, 1.0, duration, false)


func _cover(cam: Camera3D, color: Color, from_a: float, to_a: float, duration: float, free_after: bool) -> MeshInstance3D:
	if cam == null:
		return null
	var s := SphereMesh.new()
	s.radius = 0.25
	s.height = 0.5
	s.flip_faces = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 100
	mat.albedo_color = Color(color, from_a)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = mat
	cam.add_child(mi)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", to_a, duration).set_trans(Tween.TRANS_EXPO if free_after else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if free_after:
		tw.tween_callback(mi.queue_free)
	return mi
