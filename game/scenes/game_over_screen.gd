extends Control
# Overlay shown once the knockout animation has had time to play.

const BLACK_FRAMES = preload("res://animations/black_frames.tres")
const RED_FRAMES = preload("res://animations/red_frames.tres")

var prompt: Label

# winner is "black", "red", or "" for a draw. outline is the fighters' shader material.
func setup(winner: String, outline: Material) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.75)
	shade.rect_size = Vector2(1024, 600)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_add_text("GAME OVER", 50, 6.0, Color(1.0, 0.3, 0.2))
	var message = "DRAW!" if winner == "" else winner.to_upper() + " WINS!"
	_add_text(message, 170, 4.0, Color(1.0, 0.85, 0.2))
	if winner != "":
		var fighter = AnimatedSprite.new()
		fighter.frames = BLACK_FRAMES if winner == "black" else RED_FRAMES
		fighter.material = outline
		fighter.position = Vector2(512, 330)
		fighter.scale = Vector2(2.2, 2.2)
		add_child(fighter)
		fighter.play("idle")
	prompt = _add_text("", 520, 2.0, Color.white)

func _add_text(text: String, y: float, size: float, color: Color) -> Label:
	var label = Label.new()
	label.text = text
	label.align = Label.ALIGN_CENTER
	label.rect_size = Vector2(1024.0 / size, 20)
	label.rect_scale = Vector2(size, size)
	label.rect_position = Vector2(0, y)
	label.add_color_override("font_color", color)
	label.add_color_override("font_color_shadow", Color(0, 0, 0))
	add_child(label)
	return label

func set_countdown(seconds: float) -> void:
	prompt.text = "TITLE SCREEN IN %d" % int(ceil(seconds))
