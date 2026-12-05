extends Node
signal players_changed
signal reveal_started
signal drawing_started
signal drawing_ended

# Emitted by the DrawingRound scene, which runs the rounds and their timers.
signal drawing_time_up
signal prompt_stage_started(round_number: int)
signal drawing_stage_started(round_number: int)
signal all_drawing_rounds_finished

# Round the DrawingRound scene is on; it reads this when it loads and updates it each round.
var current_round: int = 1

enum Phase { LOBBY, REVEAL, DRAWING, DRAWING_DONE, SHOWING }

const DRAWING_ROUND_SCENE := "res://scenes/drawing_round.tscn"
# After the last round, how long to wait for phones that haven't sent their drawing yet.
const SUBMIT_GRACE_SECONDS := 3.0
const DRAWINGS_SCENE := "res://scenes/drawings_reveal.tscn"

var phase := Phase.LOBBY
var grace_timer := Timer.new()

# Every round's drawings: drawings[round - 1] maps peer id -> that phone's stroke list
# ({c: colour, w: width, p: [x, y, ...]} in a 1000x750 space).
var drawings: Array[Dictionary] = []
# Each round's prompt, in the same order as drawings.
var round_prompts: Array[String] = []
# This game's prompts, shuffled once so no prompt repeats between rounds.
var game_prompts: Array = []
# Round whose drawing stage ran last. Drawings sent when its time runs out arrive after the
# next prompt stage has already started, so they're filed under this, not current_round.
var drawing_round_number := 0

var MAX_PLAYERS: int = 6
var players: Dictionary[int, Player] = {}
var colors: Dictionary[Player.ColorEnum, bool] = {
	Player.ColorEnum.RED: true,
	Player.ColorEnum.GREEN: true,
	Player.ColorEnum.BLUE: true,
	Player.ColorEnum.PURPLE: true,
	Player.ColorEnum.ORANGE: true,
	Player.ColorEnum.PINK: true,
}

func _ready() -> void:
	Net.ws.peer_connected.connect(_on_peer_connected)
	Net.ws.peer_disconnected.connect(_on_peer_disconnected)
	Net.ws.message_received.connect(_on_message_received)
	grace_timer.one_shot = true
	grace_timer.timeout.connect(show_drawings)
	add_child(grace_timer)
	prompt_stage_started.connect(_on_prompt_stage_started)
	drawing_stage_started.connect(_on_drawing_stage_started)
	drawing_time_up.connect(_on_drawing_time_up)
	all_drawing_rounds_finished.connect(_on_all_rounds_finished)

#Connection

func _on_peer_connected(id: int) -> void:
	print("Phone connected: peer ", id)
	players[id] = Player.new(str(id))

func _on_peer_disconnected(id: int) -> void:
	print("Phone disconnected: peer ", id)
	players.erase(id)
	players_changed.emit()

func _on_message_received(id: int, data: Dictionary) -> void:
	# The phone currently uses "type" for join and "t" for drawing submissions.
	var message_type := str(data.get("type", data.get("t", "")))

	match message_type:
		"join":
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the join message."
			})
			add_player(id, data.get("name", "<unnamed>"))
			print("Join received from ", data.get("name", "<unnamed>"),
					" (playerId: ", data.get("playerId", "<missing>"), ")")
		"submit":
			var strokes = data.get("strokes", [])
			print("Drawing received: kind=", data.get("kind", "<missing>"),
					", strokes=", strokes.size() if strokes is Array else 0)
			store_drawing(id, strokes if strokes is Array else [])
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the drawing submission."
			})
		_:
			print("Message received from peer ", id, ": ", data)


func add_player(player_id: int, player_name: String) -> Player:
	if players.size() >= MAX_PLAYERS:
		print("Cannot add player: Maximum number of players reached.")
		return null
	if player_id in players:
		players[player_id].connect_player(player_name)
		print("Added player: ", player_name)
		print_players()
		players_changed.emit()
		return players[player_id]
	print("Player ID ", player_id, " not found in players dictionary.")
	return null


func remove_player(player: Player) -> void:
	var player_id = players.find_key(player)
	if player_id != null:
		players.erase(player_id)
		print("Removed player: ", player.player_name)
		print_players()

		players_changed.emit()


# Players who have sent their name, in join order.
func get_joined_players() -> Array[Player]:
	var joined: Array[Player] = []
	for player in players.values():
		if player.connecion_status == Player.ConnectionStatusEnum.CONNECTED:
			joined.append(player)
	return joined


func print_players() -> void:
	print("--- Current Players ---")
	for player in players.values():
		if player.connecion_status == Player.ConnectionStatusEnum.CONNECTED:
			print("Player ID: ", player.connection_id, ", Name: ", player.player_name)
	print("Total players: ", players.size())


func _input(event: InputEvent) -> void:
	if(event.is_action_pressed("next")):
		start_game()


# Lobby Start: colours and the imposter stay the same for every round of the game.
# The DrawingRound scene then runs the rounds and signals each stage.
func start_game() -> void:
	if phase != Phase.LOBBY and phase != Phase.SHOWING:
		return
	clear()
	for player in get_joined_players():
		add_color_to_player(player)
	set_imposter()
	drawings.clear()
	round_prompts.clear()
	drawing_round_number = 0
	game_prompts = Prompt.prompt_list.duplicate()
	game_prompts.shuffle()
	current_round = 1
	phase = Phase.REVEAL
	get_tree().change_scene_to_file(DRAWING_ROUND_SCENE)


# Prompt stage: phones show this round's new prompt (or that they're the imposter).
func _on_prompt_stage_started(round_number: int) -> void:
	phase = Phase.REVEAL
	var prompt := ""
	if not game_prompts.is_empty():
		prompt = str(game_prompts[(round_number - 1) % game_prompts.size()])
	round_prompts.resize(round_number)
	round_prompts[round_number - 1] = prompt
	drawings.resize(round_number)
	drawings[round_number - 1] = {}
	send_round_start(prompt)
	reveal_started.emit()
	print("Round ", round_number, " prompt: ", prompt)


# Drawing stage: every phone switches to the canvas.
func _on_drawing_stage_started(round_number: int) -> void:
	phase = Phase.DRAWING
	drawing_round_number = round_number
	send_to_joined({"type": "draw_start"})
	drawing_started.emit()
	print("Round ", round_number, " drawing started.")


# Drawing time is up: phones that haven't pressed Done send what they have right away.
func _on_drawing_time_up() -> void:
	if phase != Phase.DRAWING:
		return
	send_to_joined({"type": "draw_end"})
	phase = Phase.DRAWING_DONE
	drawing_ended.emit()
	print("Round ", drawing_round_number, " drawing ended.")


# The last round's time is up: wait for its drawings, then show every round's.
func _on_all_rounds_finished() -> void:
	phase = Phase.DRAWING_DONE
	if all_drawings_in():
		show_drawings()
	else:
		grace_timer.start(SUBMIT_GRACE_SECONDS)


# Files a phone's drawing under the round it was drawn in (one per player per round).
func store_drawing(id: int, strokes: Array) -> void:
	if drawing_round_number < 1 or phase == Phase.LOBBY or phase == Phase.SHOWING:
		return
	var round_drawings: Dictionary = drawings[drawing_round_number - 1]
	if round_drawings.has(id):
		return
	round_drawings[id] = strokes
	# Only true after the final round; between rounds the next prompt stage has already started.
	if phase == Phase.DRAWING_DONE and all_drawings_in():
		show_drawings()


# Whether every joined player has sent a drawing for the round that was drawn last.
func all_drawings_in() -> bool:
	if drawing_round_number < 1:
		return true
	var round_drawings: Dictionary = drawings[drawing_round_number - 1]
	for player in get_joined_players():
		if not round_drawings.has(int(player.connection_id)):
			return false
	return true


# Switches to the scene that shows every round's drawings.
func show_drawings() -> void:
	if phase != Phase.DRAWING_DONE:
		return
	grace_timer.stop()
	phase = Phase.SHOWING
	get_tree().change_scene_to_file(DRAWINGS_SCENE)
	print("Showing drawings from ", drawings.size(), " rounds.")


func send_to_joined(data: Dictionary) -> void:
	for player in get_joined_players():
		Net.ws.send_to(int(player.connection_id), data)


# Turns every joined phone's screen white for `duration` seconds.
func flash_all(duration: float) -> void:
	send_to_joined({"type": "flash", "duration": duration})
	print("Flash sent for ", duration, "s.")


# Each player gets their own message so imposter status stays private.
func send_round_start(prompt: String) -> void:
	for player_id in players:
		var player: Player = players[player_id]
		if player.connecion_status != Player.ConnectionStatusEnum.CONNECTED:
			continue
		Net.ws.send_to(player_id, {
			"type": "round_start",
			"color": Player.ColorEnum.keys()[player.color].to_lower(),
			"is_imposter": player.is_imposter,
			# The imposter must not know the prompt, so it isn't sent to them at all.
			"prompt": "" if player.is_imposter else prompt,
		})


func add_color_to_player(player: Player) -> void:
	var available: Array = colors.keys().filter(func(c): return colors[c])
	if available.is_empty():
		print("Not enough colors for all players.")
		return
	var color: Player.ColorEnum = available.pick_random()
	colors[color] = false
	player.color = color
	print("Assigned color ", player.color, " to player ", player.player_name)


func set_imposter() -> void:
	var joined := get_joined_players()
	if joined.is_empty():
		print("No players available to set as imposter.")
	else:
		var imposter: Player = joined.pick_random()
		imposter.is_imposter = true
		print("Player ", imposter.player_name, " is the imposter.")


func clear() -> void:
	for player in players.values():
		player.is_imposter = false
		player.color = Player.ColorEnum.NONE
	for color in colors:
		colors[color] = true
	print("New game. Player data reset.")
