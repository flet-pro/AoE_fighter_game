extends Node2D

const ImpactEffect = preload("res://scenes/impact_effect.gd")
const GameOverScreen = preload("res://scenes/game_over_screen.gd")
const TITLE_SCENE = "res://scenes/TitleScreen.tscn"
const SHAKE_BORDER = Color(0.79, 0.18, 0.24)  # shows where the shake uncovers the edge
const VICTORY_SECONDS = 6.0  # how long the winner screen stays up
const GAME_OVER_DELAY = 1.2  # lets the knockdown play first
# kind: [attacker and victim freeze ticks, victim flash ticks, shake pixels]
const FEEL = {"hit": [7, 5, 7.0], "block": [4, 0, 3.0], "guard_break": [10, 7, 11.0]}
const BurstEffect = preload("res://scenes/burst_effect.gd")
const HIT_SPARK = preload("res://assets/effects/hit_spark_sheet.png")
const SHOCKWAVE = preload("res://assets/effects/shockwave_ring_sheet.png")
# kind: [sound, burst or null, [sheet, frames, scale, tint], ...]
# burst: [radius, outer colour, core colour, ticks]
const IMPACTS = {
	"hit": ["hit", [52.0, Color(1.0, 0.42, 0.05), Color(1.0, 0.95, 0.35), 11]],
	"block": ["block", [30.0, Color(0.3, 0.6, 1.0), Color(0.85, 0.95, 1.0), 7], [SHOCKWAVE, 8, 2.4, Color(0.45, 0.78, 1.0)], [HIT_SPARK, 6, 1.8, Color(0.6, 0.85, 1.0)]],
	"guard_break": ["guard_break", [70.0, Color(1.0, 0.45, 0.1), Color(1.0, 0.95, 0.5), 14], [SHOCKWAVE, 8, 3.4, Color(1.0, 0.62, 0.15)], [HIT_SPARK, 6, 3.0, Color(1.0, 0.9, 0.3)]],
	"evade": ["dodge", null],
}

onready var round_result: Label = $HUD/RoundResult

var pending_hits = {}
var resolving_hits = false
var restarting = false
var game_over_wait = -1.0
var game_over_screen: Control = null
var victory_left = 0.0
var shake = 0.0

func _ready() -> void:
	VisualServer.set_default_clear_color(SHAKE_BORDER)
	Audio.play_fight_music()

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

func _impact_feel(kind: String, point: Vector2) -> void:
	if not FEEL.has(kind):
		return
	var feel = FEEL[kind]
	# The victim is whichever fighter the contact point is closest to.
	var black_is_victim = abs(point.x - $BlackFighter.global_position.x) < abs(point.x - $RedFighter.global_position.x)
	var victim = $BlackFighter if black_is_victim else $RedFighter
	var attacker = $RedFighter if black_is_victim else $BlackFighter
	victim.impact_react(feel[0], feel[1])
	attacker.impact_react(feel[0], 0)
	shake = feel[2]

# Shakes the arena only; the HUD is on its own canvas layer.
func _update_shake() -> void:
	var offset = Vector2(rand_range(-shake, shake), rand_range(-shake, shake) * 0.6)
	get_viewport().canvas_transform = Transform2D(0, offset)
	shake = shake * 0.8 if shake > 0.5 else 0.0

func _exit_tree() -> void:
	VisualServer.set_default_clear_color(ProjectSettings.get_setting("rendering/environment/default_clear_color"))
	get_viewport().canvas_transform = Transform2D()

func _on_fighter_impact(kind: String, point: Vector2) -> void:
	_impact_feel(kind, point)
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
	game_over_wait = GAME_OVER_DELAY
	$BlackFighter.end_round()
	$RedFighter.end_round()

func _show_game_over() -> void:
	var winner = ""
	if $BlackFighter.health > 0:
		winner = "black"
	elif $RedFighter.health > 0:
		winner = "red"
	round_result.hide()
	game_over_screen = GameOverScreen.new()
	game_over_screen.setup(winner, $BlackFighter/Visuals/AnimatedSprite.material)
	$HUD.add_child(game_over_screen)
	Audio.play_victory_music()
	victory_left = VICTORY_SECONDS
	game_over_screen.set_countdown(victory_left)

func _physics_process(delta: float) -> void:
	_update_shake()
	if game_over_screen == null:
		if game_over_wait >= 0.0:
			game_over_wait -= delta
			if game_over_wait < 0.0:
				_show_game_over()
		return
	victory_left -= delta
	game_over_screen.set_countdown(max(0.0, victory_left))
	if victory_left <= 0.0:
		_restart_round()

func _restart_round() -> void:
	if restarting:
		return
	var result = get_tree().change_scene(TITLE_SCENE)
	if result == OK:
		restarting = true
		ControllerInput.clear_presses()
	else:
		push_error("Could not return to the title screen (error %s)." % result)
