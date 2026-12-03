extends Sprite
# One-shot sprite-sheet effect from the animation pack's shared_effects.
# Advances one drawing every `ticks_per_frame` physics ticks, then frees itself.

var ticks_per_frame = 2
var tick = 0

func setup(sheet: Texture, frame_count: int, effect_scale: float, tint: Color, hold_ticks: int = 2) -> void:
	texture = sheet
	hframes = frame_count
	frame = 0
	scale = Vector2(effect_scale, effect_scale)
	modulate = tint
	ticks_per_frame = hold_ticks
	z_index = 10

func _physics_process(_delta: float) -> void:
	tick += 1
	if tick % ticks_per_frame != 0:
		return
	if frame + 1 >= hframes:
		queue_free()
	else:
		frame += 1
