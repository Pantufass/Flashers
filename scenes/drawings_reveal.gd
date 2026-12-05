extends Control

# End of the game: every round's drawings in a grid, one row per round (with its prompt)
# and one column per player (name in their colour on top).

const MAX_DRAWING_WIDTH := 300.0
const ROUND_COLUMN_WIDTH := 140.0
# Space taken by the margins, title and name row, used to fit the drawings on screen.
const RESERVED_SIZE := Vector2(40.0, 150.0)

# Same shades the phones draw with.
const PLAYER_COLORS := {
	Player.ColorEnum.RED: Color("#e53935"),
	Player.ColorEnum.GREEN: Color("#43a047"),
	Player.ColorEnum.BLUE: Color("#1e88e5"),
	Player.ColorEnum.PURPLE: Color("#ab47bc"),
	Player.ColorEnum.ORANGE: Color("#fb8c00"),
	Player.ColorEnum.PINK: Color("#ec407a"),
}

@onready var grid: GridContainer = $Layout/Grid


func _ready() -> void:
	var joined := GameManager.get_joined_players()
	var rounds := GameManager.drawings.size()
	grid.columns = joined.size() + 1
	var drawing_size := _fit_drawing_size(joined.size(), rounds)

	# Name row: an empty corner, then each player's name.
	grid.add_child(Control.new())
	for player in joined:
		grid.add_child(_make_label(player.player_name, 24, PLAYER_COLORS.get(player.color, Color.WHITE)))

	for r in rounds:
		var prompt: String = GameManager.round_prompts[r] if r < GameManager.round_prompts.size() else ""
		var round_label := _make_label("Round %d\n%s" % [r + 1, prompt], 22, Color.WHITE)
		round_label.custom_minimum_size.x = ROUND_COLUMN_WIDTH
		round_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(round_label)

		var round_drawings: Dictionary = GameManager.drawings[r]
		for player in joined:
			var view := DrawingView.new()
			view.custom_minimum_size = drawing_size
			# A player who sent nothing that round gets an empty canvas.
			view.strokes = round_drawings.get(int(player.connection_id), [])
			grid.add_child(view)


# Largest 4:3 drawing size that fits every player across and every round down.
func _fit_drawing_size(player_count: int, round_count: int) -> Vector2:
	var h_sep := grid.get_theme_constant("h_separation")
	var v_sep := grid.get_theme_constant("v_separation")
	var space := get_viewport_rect().size - RESERVED_SIZE
	var width := MAX_DRAWING_WIDTH
	if player_count > 0:
		width = minf(width, (space.x - ROUND_COLUMN_WIDTH - h_sep * player_count) / player_count)
	if round_count > 0:
		width = minf(width, (space.y - v_sep * round_count) / round_count * 4.0 / 3.0)
	width = maxf(width, 40.0)
	return Vector2(width, width * 0.75)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
