extends Node2D
# Arcade-style impact spark: a white-hot core, a jagged star, long speed streaks
# and embers that fly outward and fall.

var radius = 40.0
var color = Color(1, 1, 1)
var core_color = Color(1, 1, 1)
var life_ticks = 10
var tick = 0
var spikes = []
var streaks = []  # [angle, length factor, width]
var embers = []   # [velocity, size]

func setup(burst_radius: float, burst_color: Color, burst_core: Color, ticks: int = 10) -> void:
	radius = burst_radius
	color = burst_color
	core_color = burst_core
	life_ticks = ticks
	z_index = 11
	var turn = randf() * TAU
	for i in range(10):
		spikes.append(rand_range(0.6, 1.0))
	for i in range(7):
		streaks.append([turn + TAU * i / 7 + rand_range(-0.25, 0.25), rand_range(1.3, 2.2), rand_range(0.07, 0.15)])
	for _i in range(12):
		var a = randf() * TAU
		embers.append([Vector2(cos(a), sin(a)) * rand_range(0.11, 0.24) * radius, rand_range(0.05, 0.1) * radius])

func _physics_process(_delta: float) -> void:
	tick += 1
	if tick >= life_ticks + 6:  # embers outlive the flash
		queue_free()
	else:
		update()

func _draw() -> void:
	var progress = min(1.0, float(tick) / life_ticks)
	var alpha = 1.0 - progress * progress
	if progress < 1.0:
		var grow = lerp(0.7, 1.15, sqrt(progress))
		for streak in streaks:
			_draw_streak(streak, grow, Color(color.r, color.g, color.b, alpha))
		_draw_burst(radius * grow, Color(color.r, color.g, color.b, alpha))
		_draw_burst(radius * grow * 0.62, Color(core_color.r, core_color.g, core_color.b, alpha))
		draw_circle(Vector2.ZERO, radius * 0.38 * (1.0 - progress), Color(1, 1, 1, alpha))
		draw_arc(Vector2.ZERO, radius * (0.5 + progress * 1.3), 0, TAU, 32, Color(1, 1, 1, alpha * 0.7), 3.0, true)
	var fade = 1.0 - float(tick) / (life_ticks + 6)
	for ember in embers:
		var at = ember[0] * tick + Vector2(0, 0.35 * tick * tick)
		var tail = at - ember[0] * 1.8
		draw_line(tail, at, Color(color.r, color.g, color.b, fade), ember[1])
		draw_line(at - ember[0] * 0.7, at, Color(core_color.r, core_color.g, core_color.b, fade), ember[1] * 0.6)

func _draw_streak(streak: Array, grow: float, tint: Color) -> void:
	var along = Vector2(cos(streak[0]), sin(streak[0]))
	var side = along.tangent() * radius * streak[2]
	var base = along * radius * 0.2
	draw_colored_polygon(PoolVector2Array([base + side, along * radius * streak[1] * grow, base - side]), tint)

func _draw_burst(size: float, tint: Color) -> void:
	var points = PoolVector2Array()
	var count = spikes.size()
	for i in range(count * 2):
		var a = PI * i / count
		var r = size * spikes[i / 2] if i % 2 == 0 else size * 0.42
		points.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(points, tint)
