extends Node2D
# Title screen. The match starts once both players push their sticks down
# (or click them) together.

const ARENA_SCENE = "res://scenes/FighterTest.tscn"
const BACKGROUND = preload("res://animations/arena_background_frames.tres")
const BLACK_FRAMES = preload("res://animations/black_frames.tres")
const RED_FRAMES = preload("res://animations/red_frames.tres")
const PRESS_WINDOW = 0.5  # the two clicks may be this far apart
# Keyboard stand-ins for the stick.
const START_ACTIONS = ["p1_down", "p2_down"]

var since_press = [INF, INF]
var blink_time = 0.0
var armed = [false, false]  # a button already held at boot must be released first
var starting = false
var ready_labels = []
var prompt: Label

func _ready() -> void:
	Audio.play_title_music()
	var background = AnimatedSprite.new()
	background.frames = BACKGROUND
	background.position = Vector2(512, 300)
	background.scale = Vector2(1.86335, 1.86335)
	add_child(background)
	background.play("arena")

	var shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.rect_size = Vector2(1024, 600)
	add_child(shade)

	_add_fighter(BLACK_FRAMES, 190, false)
	_add_fighter(RED_FRAMES, 834, true)

	_add_text("AOE", 40, 7.0, Color(1.0, 0.85, 0.2))
	_add_text("FIGHTER", 135, 7.0, Color(1.0, 0.35, 0.2))
	_add_text("VS", 280, 4.0, Color(1, 1, 1))
	prompt = _add_text("BOTH PLAYERS PUSH STICK DOWN TO START", 470, 2.0, Color(1, 1, 1))
	ready_labels = [
		_add_text("P1", 535, 2.0, Color.white, -220),
		_add_text("P2", 535, 2.0, Color.white, 220),
	]

func _add_fighter(frames: SpriteFrames, x: float, flipped: bool) -> void:
	var fighter = AnimatedSprite.new()
	fighter.frames = frames
	# Same outline shader as in the match, so the black fighter stays visible.
	var template = load("res://scenes/Fighter.tscn").instance()
	fighter.material = template.get_node("Visuals/AnimatedSprite").material
	template.free()
	fighter.position = Vector2(x, 245)
	fighter.scale = Vector2(2.5, 2.5)
	fighter.flip_h = flipped
	add_child(fighter)
	fighter.play("idle")

func _add_text(text: String, y: float, size: float, color: Color, x_offset: float = 0.0) -> Label:
	var label = Label.new()
	label.text = text
	label.align = Label.ALIGN_CENTER
	label.rect_size = Vector2(1024.0 / size, 20)
	label.rect_scale = Vector2(size, size)
	label.rect_position = Vector2(x_offset, y)
	label.add_color_override("font_color", color)
	label.add_color_override("font_color_shadow", Color(0, 0, 0))
	label.add_constant_override("shadow_offset_x", 1)
	label.add_constant_override("shadow_offset_y", 1)
	add_child(label)
	return label

func _is_pressed(player: int) -> bool:
	return Input.is_action_pressed(START_ACTIONS[player]) or ControllerInput.held(player, ControllerInput.CROUCH | ControllerInput.STICK_CLICK)

func _physics_process(delta: float) -> void:
	if starting:
		return
	blink_time += delta
	prompt.visible = fmod(blink_time, 1.0) < 0.7

	var both = true
	for player in range(2):
		var pressed = _is_pressed(player)
		if not pressed:
			armed[player] = true
		since_press[player] = 0.0 if pressed and armed[player] else since_press[player] + delta
		var is_ready = since_press[player] <= PRESS_WINDOW
		both = both and is_ready
		var name = "P%d" % (player + 1)
		ready_labels[player].text = name + (" READY!" if is_ready else " - STICK DOWN")
		ready_labels[player].add_color_override("font_color", Color(0.4, 1.0, 0.4) if is_ready else Color(0.75, 0.75, 0.75))

	if both:
		starting = true
		ControllerInput.clear_presses()
		if get_tree().change_scene(ARENA_SCENE) != OK:
			starting = false
			push_error("Could not start the match.")
