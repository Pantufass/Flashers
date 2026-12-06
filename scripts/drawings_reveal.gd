extends Control

# End of the game: every finished drawing, with its prompt above it and the players who
# drew on it below (in their colours, in the order they drew).

const MAX_DRAWING_WIDTH := 320.0
const MAX_COLUMNS := 3
# Space taken by the margins, title and back button, plus each card's prompt and names rows.
const RESERVED_SIZE := Vector2(40.0, 170.0)
const CARD_TEXT_HEIGHT := 70.0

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
	$Layout/BackButton.pressed.connect(GameManager.return_to_lobby)
	var count := GameManager.drawings.size()
	grid.columns = clampi(count, 1, MAX_COLUMNS)
	var drawing_size := _fit_drawing_size(grid.columns, ceili(float(count) / grid.columns))
	for drawing in GameManager.drawings:
		grid.add_child(_make_card(drawing, drawing_size))


func _make_card(drawing: Dictionary, drawing_size: Vector2) -> Control:
	var card := VBoxContainer.new()
	card.add_child(_make_label(drawing["prompt"], 24, Color.WHITE))

	var view := DrawingView.new()
	view.custom_minimum_size = drawing_size
	view.strokes = drawing["strokes"]
	card.add_child(view)

	# Names of everyone who drew on it, each in the colour they drew with in that round.
	var names := HBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 12)
	var artists: Array = drawing["artists"]
	var artist_colors: Array = drawing["artist_colors"]
	for i in artists.size():
		var player: Player = GameManager.game_players.get(artists[i])
		if player != null:
			names.add_child(_make_label(player.player_name, 20, PLAYER_COLORS.get(artist_colors[i], Color.WHITE)))
	card.add_child(names)
	return card


# Largest 4:3 drawing size that fits the grid on screen.
func _fit_drawing_size(columns: int, rows: int) -> Vector2:
	var space := get_viewport_rect().size - RESERVED_SIZE
	var width := MAX_DRAWING_WIDTH
	width = minf(width, (space.x - grid.get_theme_constant("h_separation") * columns) / columns)
	if rows > 0:
		var height := (space.y - grid.get_theme_constant("v_separation") * rows) / rows - CARD_TEXT_HEIGHT
		width = minf(width, height * 4.0 / 3.0)
	width = maxf(width, 40.0)
	return Vector2(width, width * 0.75)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
