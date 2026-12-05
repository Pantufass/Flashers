extends Control

# Shows every player's drawing from the round that just ended, with their name in their colour.

const DRAWING_SIZE := Vector2(300, 225)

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
	grid.columns = clampi(joined.size(), 1, 3)
	for player in joined:
		grid.add_child(_make_card(player))


func _make_card(player: Player) -> Control:
	var card := VBoxContainer.new()

	var view := DrawingView.new()
	view.custom_minimum_size = DRAWING_SIZE
	# A player who sent nothing gets an empty canvas.
	view.strokes = GameManager.drawings.get(int(player.connection_id), [])
	card.add_child(view)

	var name_label := Label.new()
	name_label.text = player.player_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", PLAYER_COLORS.get(player.color, Color.WHITE))
	card.add_child(name_label)

	return card
