extends Control

# End of the game, in two parts:
# 1. Slideshow: each finished drawing on its own for SLIDE_SECONDS, with the avatars of the
#    players who drew on it in a random order, so the order doesn't give away who drew first.
# 2. Every drawing together in a grid, without prompts or names, with every player in a line
#    below it (in a random order, so it doesn't match the drawings) and the button back to the lobby.

const SLIDE_SECONDS := 12.0
const AVATAR_SIZE := Vector2(110, 110)
# Smaller avatars in the final screen's row of players, to leave room for the drawings.
const FINAL_AVATAR_SIZE := Vector2(80, 80)
const MAX_DRAWING_WIDTH := 320.0
const MAX_COLUMNS := 3
# Space taken by the margins, title, row of players and back button around the final grid.
const RESERVED_SIZE := Vector2(40.0, 290.0)

@onready var slideshow: VBoxContainer = $Slideshow
@onready var counter: Label = $Slideshow/Counter
@onready var slide_view: DrawingView = $Slideshow/View
@onready var artists_row: HBoxContainer = $Slideshow/Artists
@onready var final: VBoxContainer = $Final
@onready var grid: GridContainer = $Final/Grid
@onready var players_row: HBoxContainer = $Final/Players
@onready var final_title: Label = $Final/Title

var slide_index := -1
# The final screen's avatar for each player, so it can switch to its spotlight version.
var final_avatars: Dictionary[Player, TextureRect] = {}
var slide_timer := Timer.new()


func _ready() -> void:
	$Final/BackButton.pressed.connect(GameManager.return_to_lobby)
	slide_timer.one_shot = true
	slide_timer.timeout.connect(_show_next_slide)
	add_child(slide_timer)
	_show_next_slide()


# Shows the next drawing for SLIDE_SECONDS; after the last one, shows them all together.
func _show_next_slide() -> void:
	slide_index += 1
	var drawings: Array[Dictionary] = GameManager.drawings
	if slide_index >= drawings.size():
		_show_all()
		return

	var drawing: Dictionary = drawings[slide_index]
	counter.text = "%d / %d" % [slide_index + 1, drawings.size()]
	slide_view.strokes = drawing["strokes"]

	for child in artists_row.get_children():
		child.queue_free()
	var artists: Array = drawing["artists"].duplicate()
	artists.shuffle()
	for id in artists:
		var player: Player = GameManager.game_players.get(id)
		if player != null:
			artists_row.add_child(_make_artist(player, AVATAR_SIZE))

	slide_timer.start(SLIDE_SECONDS)


# A player's lobby avatar with their name under it.
func _make_artist(player: Player, avatar_size: Vector2) -> Control:
	var box := VBoxContainer.new()
	var avatar := TextureRect.new()
	avatar.texture = player.get_avatar()
	avatar.custom_minimum_size = avatar_size
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(avatar)
	box.add_child(_make_label(player.player_name, 20))
	return box


# The final screen: every drawing in a grid, nothing else on the cards, and everyone who
# played in one line under it, shuffled.
func _show_all() -> void:
	slideshow.hide()
	final.show()
	var count := GameManager.drawings.size()
	grid.columns = clampi(count, 1, MAX_COLUMNS)
	var drawing_size := _fit_drawing_size(grid.columns, ceili(float(count) / grid.columns))
	for drawing in GameManager.drawings:
		var view := DrawingView.new()
		view.custom_minimum_size = drawing_size
		view.strokes = drawing["strokes"]
		grid.add_child(view)

	var everyone: Array = GameManager.game_players.values()
	everyone.shuffle()
	for player in everyone:
		var artist := _make_artist(player, FINAL_AVATAR_SIZE)
		players_row.add_child(artist)
		final_avatars[player] = artist.get_child(0)
	GameManager.vote_cast.connect(_on_vote_cast)
	GameManager.voting_ended.connect(_on_voting_ended)
	GameManager.start_voting()


# The title counts down the voting time on the TV.
func _process(_delta: float) -> void:
	if GameManager.voting:
		final_title.text = "Who's the imposter?  %d" % ceili(GameManager.vote_time_left())


# A player with SUSPECT_VOTES or more gets the spotlight version of their avatar
# (c1 -> spotlight1, ...); it goes back to normal if they lose votes.
func _on_vote_cast(_voter: Player, _target: Player) -> void:
	for player in final_avatars:
		var avatar := player.get_avatar()
		if player.imposter_votes >= GameManager.SUSPECT_VOTES:
			avatar = _spotlight_version(avatar)
		final_avatars[player].texture = avatar


# ".../player icons/c1.png" -> ".../player icons/spotlight1.png"; the same texture when there's none.
func _spotlight_version(avatar: Texture2D) -> Texture2D:
	if avatar == null:
		return null
	var file := avatar.resource_path.get_file()
	if not file.begins_with("c"):
		return avatar
	var path := avatar.resource_path.get_base_dir().path_join("spotlight" + file.substr(1))
	return load(path) if ResourceLoader.exists(path) else avatar


func _on_voting_ended() -> void:
	final_title.text = "Voting over!"


# Largest 4:3 drawing size that fits the grid on screen.
func _fit_drawing_size(columns: int, rows: int) -> Vector2:
	var space := get_viewport_rect().size - RESERVED_SIZE
	var width := MAX_DRAWING_WIDTH
	width = minf(width, (space.x - grid.get_theme_constant("h_separation") * columns) / columns)
	if rows > 0:
		var height := (space.y - grid.get_theme_constant("v_separation") * rows) / rows
		width = minf(width, height * 4.0 / 3.0)
	width = maxf(width, 40.0)
	return Vector2(width, width * 0.75)


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
