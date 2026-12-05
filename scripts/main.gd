extends Node3D
## Entry point. Builds every system and wires them together, then hands control to the
## SimDirector. Everything is created in code so the project stays easy to read and the
## Blender assets can drop in later without rebuilding scenes by hand.

const PlayerRig = preload("res://scripts/player/player_rig.gd")
const Ship = preload("res://scripts/world/ship.gd")
const Patient = preload("res://scripts/world/patient.gd")
const AudioDirector = preload("res://scripts/audio/audio_director.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const BleedSystem = preload("res://scripts/sim/bleed_system.gd")
const CprSystem = preload("res://scripts/sim/cpr_system.gd")
const Tracker = preload("res://scripts/sim/performance_tracker.gd")
const AriaGuide = preload("res://scripts/ui/aria_guide.gd")
const Dashboard = preload("res://scripts/ui/dashboard.gd")
const ModeMenu = preload("res://scripts/ui/mode_menu.gd")
const SimDirector = preload("res://scripts/sim/sim_director.gd")


func _ready() -> void:
	Engine.physics_ticks_per_second = 90  # match common headset refresh for smooth hand tracking

	var audio = _add(AudioDirector.new(), "Audio")
	var ship = _add(Ship.new(), "Ship")
	var patient = _add(Patient.new(), "Patient")
	var player = _add(PlayerRig.new(), "Player")
	var fx = _add(Fx.new(), "Fx")

	var bleed = BleedSystem.new()
	bleed.player = player
	bleed.patient = patient
	bleed.audio = audio
	bleed.kit_position = ship.kit_position
	_add(bleed, "BleedSystem")
	bleed.setup_in_kit()

	var cpr = CprSystem.new()
	cpr.player = player
	cpr.patient = patient
	cpr.audio = audio
	_add(cpr, "CprSystem")

	var tracker = _add(Tracker.new(), "Tracker")

	var guide = AriaGuide.new()
	guide.audio = audio
	guide.player = player
	_add(guide, "ARIA")

	var dashboard = Dashboard.new()
	dashboard.audio = audio
	_add(dashboard, "Dashboard")

	var menu = ModeMenu.new()
	menu.player = player
	menu.audio = audio
	_add(menu, "ModeMenu")

	var director = SimDirector.new()
	director.ship = ship
	director.patient = patient
	director.player = player
	director.audio = audio
	director.fx = fx
	director.bleed = bleed
	director.cpr = cpr
	director.tracker = tracker
	director.guide = guide
	director.dashboard = dashboard
	director.menu = menu
	_add(director, "SimDirector")
	director.start()


func _add(node: Node, node_name: String) -> Node:
	node.name = node_name
	add_child(node)
	return node
