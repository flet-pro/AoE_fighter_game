extends Node2D

const ImpactEffect = preload("res://scenes/impact_effect.gd")
const BurstEffect = preload("res://scenes/burst_effect.gd")
const HIT_SPARK = preload("res://assets/effects/hit_spark_sheet.png")
const SHOCKWAVE = preload("res://assets/effects/shockwave_ring_sheet.png")
# kind: [sound, burst or null, [sheet, frames, scale, tint], ...]
# burst: [radius, outer colour, core colour, ticks]
const IMPACTS = {
	"hit": ["hit", [44.0, Color(1.0, 0.55, 0.15), Color(1.0, 0.97, 0.8), 9], [SHOCKWAVE, 8, 2.0, Color(1, 0.85, 0.5, 0.8)], [HIT_SPARK, 6, 3.4, Color(1, 0.96, 0.75)]],
	"block": ["block", [30.0, Color(0.3, 0.6, 1.0), Color(0.85, 0.95, 1.0), 7], [SHOCKWAVE, 8, 2.4, Color(0.45, 0.78, 1.0)], [HIT_SPARK, 6, 1.8, Color(0.6, 0.85, 1.0)]],
	"guard_break": ["guard_break", [70.0, Color(1.0, 0.45, 0.1), Color(1.0, 0.95, 0.5), 14], [SHOCKWAVE, 8, 3.4, Color(1.0, 0.62, 0.15)], [HIT_SPARK, 6, 3.0, Color(1.0, 0.9, 0.3)]],
	"evade": ["dodge", null],
}

onready var round_result: Label = $HUD/RoundResult

var pending_hits = {}
var resolving_hits = false
var restarting = false

func _on_attack_landed(target, damage: int, attack_type: String) -> void:
	if pending_hits.empty():
		call_deferred("_resolve_hits")
	pending_hits[target] = [damage, attack_type]

func _resolve_hits() -> void:
	resolving_hits = true
	for target in pending_hits:
		var hit = pending_hits[target]
		target.take_damage(hit[0], hit[1])
	pending_hits.clear()
	resolving_hits = false
	if $BlackFighter.health == 0 or $RedFighter.health == 0:
		_show_result()

func _on_fighter_knocked_out(_fighter_name: String) -> void:
	if not resolving_hits:
		_show_result()

func _on_fighter_impact(kind: String, point: Vector2) -> void:
	var impact = IMPACTS[kind]
	Audio.play_sfx(impact[0])
	if impact[1] != null:
		var burst = BurstEffect.new()
		burst.setup(impact[1][0], impact[1][1], impact[1][2], impact[1][3])
		burst.position = point
		add_child(burst)
	for index in range(2, impact.size()):
		var spec = impact[index]
		var effect = ImpactEffect.new()
		effect.setup(spec[0], spec[1], spec[2], spec[3])
		effect.position = point
		add_child(effect)

func _on_guard_broken_changed(is_broken: bool, bar_path: String) -> void:
	# A broken guard bar turns grey until it has refilled enough to use again.
	get_node(bar_path).modulate = Color(0.45, 0.45, 0.45) if is_broken else Color(1, 1, 1)

func _show_result() -> void:
	ControllerInput.clear_presses()
	if $BlackFighter.health == 0 and $RedFighter.health == 0:
		round_result.text = "Draw!"
	elif $BlackFighter.health == 0:
		round_result.text = "Black was knocked out!"
	else:
		round_result.text = "Red was knocked out!"
	round_result.show()
	$BlackFighter.end_round()
	$RedFighter.end_round()

func _physics_process(_delta: float) -> void:
	if round_result.visible and (ControllerInput.just_pressed(0, ControllerInput.BUTTONS)
			or ControllerInput.just_pressed(1, ControllerInput.BUTTONS)):
		_restart_round()

func _unhandled_input(event: InputEvent) -> void:
	if not round_result.visible or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return

	get_tree().set_input_as_handled()
	_restart_round()

func _restart_round() -> void:
	if restarting:
		return
	var result = get_tree().reload_current_scene()
	if result == OK:
		restarting = true
		ControllerInput.clear_presses()
	else:
		push_error("Could not restart the round (error %s)." % result)
