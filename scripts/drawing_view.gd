extends Control
class_name DrawingView

# Draws a phone drawing: strokes in the phone's fixed 1000x750 space, scaled to fit this control.

const LOGICAL_SIZE := Vector2(1000, 750)
const BACKGROUND := Color("#0a0711") # same as the phone canvas

# Each stroke is {c: "#rrggbb", w: width, p: [x0, y0, x1, y1, ...]}.
var strokes: Array = []:
	set(value):
		strokes = value
		queue_redraw()


func _ready() -> void:
	# Anything outside the drawing's square is cut off (the view is sized 4:3, so the square is the view).
	clip_contents = true
	resized.connect(queue_redraw)


func _draw() -> void:
	# Fit the 4:3 drawing inside this control, centred.
	var fit_scale := minf(size.x / LOGICAL_SIZE.x, size.y / LOGICAL_SIZE.y)
	var offset := (size - LOGICAL_SIZE * fit_scale) / 2.0
	draw_rect(Rect2(offset, LOGICAL_SIZE * fit_scale), BACKGROUND)

	for stroke in strokes:
		if not stroke is Dictionary:
			continue
		var points: Array = stroke.get("p", [])
		if points.size() < 2:
			continue
		var color := Color.html(str(stroke.get("c", "#ffffff")))
		var width := float(stroke.get("w", 8)) * fit_scale

		# Round caps and joins like the phone: a circle at every point, lines between them.
		var prev := offset + Vector2(float(points[0]), float(points[1])) * fit_scale
		draw_circle(prev, width / 2.0, color)
		for i in range(2, points.size() - 1, 2):
			var point := offset + Vector2(float(points[i]), float(points[i + 1])) * fit_scale
			draw_line(prev, point, color, width, true)
			draw_circle(point, width / 2.0, color)
			prev = point
