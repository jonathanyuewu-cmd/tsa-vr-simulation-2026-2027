extends Node3D
## Severe (arterial) thigh bleed. Correct care, in order:
##   1. Direct pressure on the wound (hand on the wound + hold GRIP)
##   2. Take the tourniquet from the trauma kit
##   3. Place it 2–3 inches (5–8 cm) ABOVE the wound — toward the heart, never on a joint
##   4. Twist the windlass (hold GRIP on it) until the bleeding stops
## Blood volume drains every second the bleeding isn't controlled. Every action is timed
## for the analytics dashboard.

const Mk = preload("res://scripts/util/mk.gd")

signal pressure_started
signal tourniquet_picked
signal tourniquet_placed(good: bool, reason: String)
signal bleeding_controlled
signal bled_out
signal tighten_progress(amount: float)

const BASE_RATE := 1.5          # % blood volume lost per second, untreated
const PRESSURE_FACTOR := 0.3    # direct pressure slows it to 30%
const FATAL_LEVEL := 45.0       # below this % the patient dies
const TIGHTEN_TIME := 2.4       # seconds of holding grip on the windlass
const GRAB_RADIUS := 0.13

var player
var patient
var audio
var kit_position := Vector3.ZERO

var active := false
var blood_volume := 100.0
var pressure := false
var tq_state := "kit"   # kit | held | placed | tight
var tq_hand := ""
var tighten := 0.0
var t := 0.0

# --- metrics ---
var time_pressure := -1.0
var time_picked := -1.0
var time_placed := -1.0
var time_controlled := -1.0
var placement_attempts := 0
var placement_error_cm := -1.0
var pressure_seconds := 0.0

var tq_rolled: Node3D
var tq_applied: Node3D
var _tick := 0.0
var _was_gripping := false


func _ready() -> void:
	_build_tourniquet()


func _build_tourniquet() -> void:
	var strap := Mk.mat(Color(0.06, 0.06, 0.07), 0.0, 0.85)
	var red := Mk.mat(Color(0.8, 0.05, 0.05), 0.1, 0.5)
	# Rolled-up tourniquet (in the kit / in the hand)
	tq_rolled = Node3D.new()
	add_child(tq_rolled)
	var roll := CylinderMesh.new()
	roll.top_radius = 0.035
	roll.bottom_radius = 0.035
	roll.height = 0.07
	var roll_mi := Mk.mesh(tq_rolled, roll, Vector3.ZERO, strap)
	roll_mi.rotation_degrees = Vector3(0, 0, 90)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.007
	rod.bottom_radius = 0.007
	rod.height = 0.12
	var rod_mi := Mk.mesh(tq_rolled, rod, Vector3(0, 0.04, 0), red)
	rod_mi.rotation_degrees = Vector3(0, 0, 90)
	var glow := SphereMesh.new()
	glow.radius = 0.06
	glow.height = 0.12
	var halo := Mk.mesh(tq_rolled, glow, Vector3.ZERO, Mk.holo(Color(1, 0.5, 0.1), 0.12))
	halo.name = "Halo"
	# Applied tourniquet: a band around the thigh + the windlass rod on top
	tq_applied = Node3D.new()
	var band := TorusMesh.new()
	band.inner_radius = 0.074
	band.outer_radius = 0.094
	Mk.mesh(tq_applied, band, Vector3.ZERO, strap)
	var rod2 := CylinderMesh.new()
	rod2.top_radius = 0.008
	rod2.bottom_radius = 0.008
	rod2.height = 0.13
	var windlass := Mk.mesh(tq_applied, rod2, Vector3(0.1, 0, 0), red)
	windlass.name = "Windlass"
	windlass.rotation_degrees = Vector3(90, 0, 0)
	tq_applied.visible = false


func setup_in_kit() -> void:
	tq_state = "kit"
	tq_rolled.visible = true
	tq_applied.visible = false
	tq_rolled.global_position = kit_position + Vector3(0, 0.2, 0)


func begin() -> void:
	active = true
	t = 0.0
	blood_volume = 100.0
	setup_in_kit()
	if patient.tq_zone and tq_applied.get_parent() != patient.body:
		if tq_applied.get_parent():
			tq_applied.get_parent().remove_child(tq_applied)
		patient.body.add_child(tq_applied)


func _physics_process(delta: float) -> void:
	if not active:
		return
	t += delta
	var wound: Vector3 = patient.wound_point.global_position

	# 1) Direct pressure
	var pressing: bool = player.any_grip_near(wound, 0.12) != "" and tq_state != "held"
	if pressing:
		pressure_seconds += delta
		if time_pressure < 0.0:
			time_pressure = t
			pressure_started.emit()
			player.haptic("both", 0.3, 0.1)
	pressure = pressing

	# 2) Tourniquet handling
	match tq_state:
		"kit":
			var halo := tq_rolled.get_node("Halo") as Node3D
			halo.scale = Vector3.ONE * (1.0 + 0.25 * sin(t * 6.0))
			var side: String = player.any_grip_near(tq_rolled.global_position, GRAB_RADIUS)
			if side != "" and not _was_gripping_side(side):
				tq_hand = side
				tq_state = "held"
				if time_picked < 0.0:
					time_picked = t
				tourniquet_picked.emit()
				player.haptic(side, 0.5, 0.06)
				if audio:
					audio.play("ui_click", -6.0)
		"held":
			var hp: Vector3 = player.hand_position(tq_hand)
			tq_rolled.global_position = hp
			if not player.is_gripping(tq_hand):
				_try_place(hp)
		"placed":
			var w := tq_applied.get_node("Windlass") as Node3D
			var side2: String = player.any_grip_near(w.global_position, 0.14)
			if side2 != "":
				tighten = minf(1.0, tighten + delta / TIGHTEN_TIME)
				w.rotate(Vector3.RIGHT, delta * 9.0)  # spin the windlass rod around the strap
				_tick += delta
				if _tick > 0.22:
					_tick = 0.0
					player.haptic(side2, 0.25 + tighten * 0.5, 0.04)
					if audio:
						audio.play("ratchet", -4.0, 0.9 + tighten * 0.4)
				tighten_progress.emit(tighten)
				if tighten >= 1.0:
					tq_state = "tight"
					time_controlled = t
					bleeding_controlled.emit()
					player.haptic(side2, 0.8, 0.15)
	_was_gripping = player.is_gripping("left") or player.is_gripping("right")

	# 3) Blood loss
	var rate := BASE_RATE
	if tq_state == "tight":
		rate = 0.0
	else:
		if pressure:
			rate *= PRESSURE_FACTOR
		rate *= 1.0 - tighten * 0.85
	blood_volume -= rate * delta
	patient.set_bleed(rate / BASE_RATE)
	patient.set_blood_lost(100.0 - blood_volume)
	if tq_state == "tight":
		active = false
	if blood_volume <= FATAL_LEVEL:
		active = false
		patient.set_bleed(0.0)
		bled_out.emit()


func _was_gripping_side(_side: String) -> bool:
	# Require a fresh grab (grip pressed near the item) rather than sweeping a closed fist past it.
	return _was_gripping and not player.is_vr


func _try_place(drop: Vector3) -> void:
	var local: Vector3 = patient.local_on_body(drop)
	var on_right_leg := absf(local.z - 0.1) < 0.14 and local.x > -0.2 and local.x < 0.25
	var in_leg_range := local.y > 0.25 and local.y < 1.0
	if not (on_right_leg and in_leg_range):
		# Dropped somewhere else: it goes back to the kit.
		setup_in_kit()
		return
	placement_attempts += 1
	var y := local.y
	var wound_y: float = patient.WOUND_Y
	var ideal_y: float = patient.IDEAL_TQ_Y
	var reason := ""
	var good := false
	if y < wound_y + 0.02:
		reason = "Too low — a tourniquet goes 2–3 inches ABOVE the wound (between the wound and the hip), never below it or on the knee."
	elif y > patient.HIP_Y - 0.03:
		reason = "Too high — that's the hip joint/groin. Place it 2–3 inches above the wound."
	else:
		good = true
		if y > wound_y + 0.15:
			reason = "Placed higher than needed, but it will work. Ideal is 2–3 inches above the wound."
	placement_error_cm = absf(y - ideal_y) * 100.0
	if good:
		tq_state = "placed"
		tighten = 0.0
		time_placed = t
		tq_rolled.visible = false
		tq_applied.visible = true
		tq_applied.position = Vector3(0, clampf(y, wound_y + 0.03, patient.HIP_Y - 0.05), 0.1)
		tq_applied.rotation = Vector3.ZERO
		if audio:
			audio.play("ui_click", -4.0, 0.8)
	else:
		setup_in_kit()
	tourniquet_placed.emit(good, reason)


func blood_lost_percent() -> float:
	return 100.0 - blood_volume
