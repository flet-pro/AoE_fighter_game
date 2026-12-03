extends Node2D
# Three stars orbit above a stunned fighter's head. Stars behind the head are
# drawn smaller and dimmer so the ring reads as a circle seen from the side.

const STAR_COUNT = 3
const ORBIT_RADIUS = Vector2(36, 10)
const ORBIT_SPEED = 5.0  # radians per second
const STAR_SIZE = 12.0
const STAR_COLOR = Color(1.0, 0.86, 0.2)
const OUTLINE_COLOR = Color(0.1, 0.08, 0.05)

var angle = 0.0

func _ready() -> void:
	set_process(visible)

func set_active(active: bool) -> void:
	if active == visible:
		return
	visible = active
	set_process(active)
	update()

func _process(delta: float) -> void:
	angle = fmod(angle + ORBIT_SPEED * delta, TAU)
	update()

func _draw() -> void:
	var stars = []
	for index in range(STAR_COUNT):
		var a = angle + TAU * index / STAR_COUNT
		# sin(a) > 0 is the near side of the orbit.
		stars.append([sin(a), Vector2(cos(a) * ORBIT_RADIUS.x, sin(a) * ORBIT_RADIUS.y)])
	stars.sort_custom(self, "_far_first")
	for star in stars:
		var depth = (star[0] + 1.0) * 0.5
		var size = STAR_SIZE * lerp(0.65, 1.1, depth)
		var tint = STAR_COLOR.darkened(lerp(0.35, 0.0, depth))
		_draw_star(star[1], size, tint)

func _far_first(a, b) -> bool:
	return a[0] < b[0]

func _draw_star(center: Vector2, size: float, color: Color) -> void:
	var points = PoolVector2Array()
	for i in range(10):
		var radius = size if i % 2 == 0 else size * 0.45
		var a = -PI / 2 + i * PI / 5 + angle * 1.5
		points.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, OUTLINE_COLOR, 1.5, true)
