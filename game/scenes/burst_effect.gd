extends Node2D
# Arcade-style impact flash: a jagged starburst that pops out and fades.

var radius = 40.0
var color = Color(1, 1, 1)
var core_color = Color(1, 1, 1)
var life_ticks = 10
var tick = 0
var spikes = []

func setup(burst_radius: float, burst_color: Color, burst_core: Color, ticks: int = 10) -> void:
	radius = burst_radius
	color = burst_color
	core_color = burst_core
	life_ticks = ticks
	z_index = 11
	rotation = randf() * TAU
	for _i in range(12):
		spikes.append(rand_range(0.55, 1.0))

func _physics_process(_delta: float) -> void:
	tick += 1
	if tick >= life_ticks:
		queue_free()
	else:
		update()

func _draw() -> void:
	var progress = float(tick) / life_ticks
	var grow = lerp(0.55, 1.1, sqrt(progress))
	var alpha = 1.0 - progress * progress
	_draw_burst(radius * grow, Color(color.r, color.g, color.b, alpha))
	_draw_burst(radius * grow * 0.5, Color(core_color.r, core_color.g, core_color.b, alpha))

func _draw_burst(size: float, tint: Color) -> void:
	var points = PoolVector2Array()
	var count = spikes.size()
	for i in range(count * 2):
		var a = PI * i / count
		var r = size * spikes[i / 2] if i % 2 == 0 else size * 0.32
		points.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(points, tint)
