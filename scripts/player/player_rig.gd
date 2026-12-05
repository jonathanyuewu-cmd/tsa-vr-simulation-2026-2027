extends Node3D
## The player. In a headset: OpenXR origin + camera + two tracked controllers with XR Tools gloves.
## Without a headset (for testing on the laptop screen) it falls back to a desktop camera:
##   Right mouse (hold) = look around      Left mouse (hold) = GRIP (hands go where you point)
##   Space (hold) = push down 5.5 cm (a correct CPR compression)    Q (hold) = shallow 3 cm push
## Every system asks this script for hand positions / grip / haptics, so the sim code works the
## same in VR and on desktop.

signal mode_ready(is_vr: bool)

const HAND_SCENES := {
	"left": "res://addons/godot-xr-tools/hands/scenes/lowpoly/left_tac_glove_low.tscn",
	"right": "res://addons/godot-xr-tools/hands/scenes/lowpoly/right_tac_glove_low.tscn",
}
const START_POS := Vector3(0.0, 0.0, 0.75)

var is_vr := false
var origin: XROrigin3D
var xr_camera: XRCamera3D
var controllers := {}
var desk_camera: Camera3D

var _desk_hands := {}
var _desk_target := Vector3(0.0, 1.2, 0.2)
var _desk_push := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _looking := false
var _shake_time := 0.0
var _shake_amount := 0.0
var _cam_base := Vector3.ZERO
var _look_tween: Tween


func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and (xr.is_initialized() or xr.initialize()):
		is_vr = true
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_build_vr()
	else:
		_build_desktop()
	mode_ready.emit.call_deferred(is_vr)


func _build_vr() -> void:
	origin = XROrigin3D.new()
	origin.position = START_POS
	add_child(origin)
	xr_camera = XRCamera3D.new()
	xr_camera.near = 0.03
	origin.add_child(xr_camera)
	xr_camera.current = true
	for side in ["left", "right"]:
		var c := XRController3D.new()
		c.name = "LeftHand" if side == "left" else "RightHand"
		c.tracker = &"left_hand" if side == "left" else &"right_hand"
		origin.add_child(c)
		controllers[side] = c
		var path: String = HAND_SCENES[side]
		if ResourceLoader.exists(path):
			var hand_scene: PackedScene = load(path)
			c.add_child(hand_scene.instantiate())


func _build_desktop() -> void:
	desk_camera = Camera3D.new()
	desk_camera.fov = 72.0
	desk_camera.near = 0.03
	desk_camera.position = Vector3(0.0, 1.35, 1.2)
	add_child(desk_camera)
	desk_camera.current = true
	_cam_base = desk_camera.position
	look_at_point(Vector3(0.0, 1.25, 0.2), 0.0)
	for side in ["left", "right"]:
		var s := SphereMesh.new()
		s.radius = 0.035
		s.height = 0.07
		var mi := MeshInstance3D.new()
		mi.mesh = s
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.15, 0.15, 0.17)
		m.roughness = 0.8
		mi.material_override = m
		add_child(mi)
		_desk_hands[side] = mi
	_add_desktop_help()


func _add_desktop_help() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var lbl := Label.new()
	lbl.text = "DESKTOP TEST MODE (no headset found)\nRight-drag: look   Left-hold: grip / hands follow mouse\nSpace: compress (good)   Q: shallow compress   1/2: pick mode   R: restart   K: skip phase (dev)"
	lbl.position = Vector2(14, 10)
	lbl.add_theme_color_override("font_color", Color(0.6, 0.95, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	layer.add_child(lbl)


# ---------------------------------------------------------------- desktop controls

func _unhandled_input(event: InputEvent) -> void:
	if is_vr:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_looking = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _looking:
		_yaw -= event.relative.x * 0.004
		_pitch = clampf(_pitch - event.relative.y * 0.004, -1.45, 1.45)
		desk_camera.rotation = Vector3(_pitch, _yaw, 0.0)


func _physics_process(delta: float) -> void:
	if is_vr:
		return
	# Hands follow the point under the mouse (unless we're mid-compression).
	var target_push := 0.0
	if Input.is_key_pressed(KEY_SPACE):
		target_push = 0.055
	elif Input.is_key_pressed(KEY_Q):
		target_push = 0.03
	if target_push == 0.0 and _desk_push < 0.004 and not _looking:
		var mp := get_viewport().get_mouse_position()
		var from := desk_camera.project_ray_origin(mp)
		var dir := desk_camera.project_ray_normal(mp)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 8.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			_desk_target = from + dir * 0.9
		else:
			var p: Vector3 = hit["position"]
			_desk_target = p + Vector3.UP * 0.035
	_desk_push = move_toward(_desk_push, target_push, delta * 1.1)
	var base := _desk_target - Vector3.UP * _desk_push
	(_desk_hands["left"] as Node3D).global_position = base + Vector3(-0.03, 0.0, 0.0)
	(_desk_hands["right"] as Node3D).global_position = base + Vector3(0.03, 0.02, 0.0)


func _process(delta: float) -> void:
	if is_vr or desk_camera == null:
		return
	if _shake_time > 0.0:
		_shake_time -= delta
		var k := _shake_amount * clampf(_shake_time, 0.0, 1.0)
		desk_camera.position = _cam_base + Vector3(randf_range(-k, k), randf_range(-k, k), randf_range(-k, k))
	else:
		desk_camera.position = _cam_base


# ---------------------------------------------------------------- API used by the simulation

func hand_position(side: String) -> Vector3:
	if is_vr:
		var c: XRController3D = controllers[side]
		return c.global_position
	return (_desk_hands[side] as Node3D).global_position


func is_gripping(side: String) -> bool:
	if is_vr:
		var c: XRController3D = controllers[side]
		return c.get_float("grip") > 0.55 or c.is_button_pressed("grip_click")
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func any_grip_near(point: Vector3, radius: float) -> String:
	## Returns "left"/"right" if that hand is gripping within radius of point, else "".
	for side in ["left", "right"]:
		if is_gripping(side) and hand_position(side).distance_to(point) < radius:
			return side
	return ""


func any_hand_near(point: Vector3, radius: float) -> String:
	for side in ["left", "right"]:
		if hand_position(side).distance_to(point) < radius:
			return side
	return ""


func haptic(side: String, amplitude: float, duration: float) -> void:
	if not is_vr:
		return
	if side == "both":
		haptic("left", amplitude, duration)
		haptic("right", amplitude, duration)
		return
	if controllers.has(side):
		var c: XRController3D = controllers[side]
		c.trigger_haptic_pulse("haptic", 0.0, amplitude, duration, 0.0)


func view_camera() -> Camera3D:
	return xr_camera if is_vr else desk_camera


func head_position() -> Vector3:
	return view_camera().global_position


func shake(amount: float, duration: float) -> void:
	## Camera shake is DESKTOP ONLY. In VR we never move the camera (motion sickness) —
	## impacts are sold with haptics, light, sound and world effects instead.
	if is_vr:
		haptic("both", clampf(amount * 12.0, 0.2, 1.0), duration)
		return
	_shake_amount = amount
	_shake_time = duration


func look_at_point(point: Vector3, duration := 0.8) -> void:
	## Desktop only: smoothly turn the camera to look at a point.
	if is_vr or desk_camera == null:
		return
	var probe := Transform3D(Basis(), desk_camera.global_position).looking_at(point, Vector3.UP)
	var e := probe.basis.get_euler()
	if _look_tween:
		_look_tween.kill()
	if duration <= 0.0:
		_pitch = e.x
		_yaw = e.y
		desk_camera.rotation = Vector3(_pitch, _yaw, 0.0)
		return
	_look_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_look_tween.tween_property(self, "_pitch", e.x, duration)
	_look_tween.tween_property(self, "_yaw", e.y, duration)
	_look_tween.tween_method(func(_v: float) -> void: desk_camera.rotation = Vector3(_pitch, _yaw, 0.0), 0.0, 1.0, duration)


func move_desktop_camera(pos: Vector3, look: Vector3, duration := 1.0) -> void:
	if is_vr or desk_camera == null:
		return
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "_cam_base", pos, duration)
	look_at_point(look, duration)
