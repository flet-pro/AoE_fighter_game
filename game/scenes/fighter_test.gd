extends Node2D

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
