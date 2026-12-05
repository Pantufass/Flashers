extends Node
signal players_changed
signal reveal_started
signal drawing_started
signal drawing_ended

signal drawing_time_up
signal prompt_stage_started(round_number: int)
signal drawing_stage_started(round_number: int)
signal all_drawing_rounds_finished
# Emitted by the DrawingRound scene when its DrawingTimer runs out.


var current_round: int = 1

enum Phase { LOBBY, REVEAL, DRAWING, DRAWING_DONE, SHOWING }

# Reveal length, counted down on the lobby screen while phones show the prompt.
# The drawing phase is timed by the DrawingRound scene's own DrawingTimer.
const REVEAL_SECONDS := 5.0
const DRAWING_ROUND_SCENE := "res://scenes/drawing_round.tscn"
# After time is up, how long to wait for phones that haven't sent their drawing yet.
const SUBMIT_GRACE_SECONDS := 3.0
const DRAWINGS_SCENE := "res://scenes/drawings_reveal.tscn"

var phase := Phase.LOBBY
var phase_timer := Timer.new()

# This round's drawings by peer id; each is the phone's stroke list
# ({c: colour, w: width, p: [x, y, ...]} in a 1000x750 space).
var drawings: Dictionary[int, Array] = {}

# Countdown label on the main screen; the scene that shows it assigns it in its _ready.
var timer_label: Label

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
	phase_timer.one_shot = true
	phase_timer.timeout.connect(_on_phase_timer_timeout)
	add_child(phase_timer)
	drawing_time_up.connect(_on_drawing_time_up)


func _process(_delta: float) -> void:
	# Show the reveal countdown as whole seconds (5..1).
	if phase == Phase.REVEAL and not phase_timer.is_stopped():
		_set_timer_text(str(ceili(phase_timer.time_left)))


# Updates the countdown label, if the current scene has one.
func _set_timer_text(text: String) -> void:
	if not is_instance_valid(timer_label):
		return
	timer_label.text = text
	timer_label.show()


func _on_phase_timer_timeout() -> void:
	match phase:
		Phase.REVEAL:
			start_drawing()
		Phase.DRAWING_DONE:
			# Some phones never sent their drawing; show what we have.
			show_drawings()


func _on_drawing_time_up() -> void:
	if phase == Phase.DRAWING:
		end_drawing()
	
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
		start_round()


func start_round() -> void:
	clear()
	drawings.clear()
	for player in get_joined_players():
		add_color_to_player(player)
	set_imposter()
	send_round_start()
	phase = Phase.REVEAL
	phase_timer.start(REVEAL_SECONDS)
	reveal_started.emit()


# Reveal countdown ended: tells every phone to switch to the canvas and shows the
# DrawingRound scene, whose DrawingTimer emits drawing_time_up when time runs out.
func start_drawing() -> void:
	send_to_joined({"type": "draw_start"})
	phase = Phase.DRAWING
	get_tree().change_scene_to_file(DRAWING_ROUND_SCENE)
	drawing_started.emit()
	print("Drawing phase started.")


# Drawing time is up: phones that haven't pressed Done send what they have right away.
func end_drawing() -> void:
	send_to_joined({"type": "draw_end"})
	phase = Phase.DRAWING_DONE
	drawing_ended.emit()
	print("Drawing phase ended.")
	if all_drawings_in():
		show_drawings()
	else:
		phase_timer.start(SUBMIT_GRACE_SECONDS)


# Keeps a phone's drawing for this round; shows them all once the last one arrives after time is up.
func store_drawing(id: int, strokes: Array) -> void:
	if phase != Phase.DRAWING and phase != Phase.DRAWING_DONE:
		return
	drawings[id] = strokes
	if phase == Phase.DRAWING_DONE and all_drawings_in():
		show_drawings()


func all_drawings_in() -> bool:
	for player in get_joined_players():
		if not drawings.has(int(player.connection_id)):
			return false
	return true


# Switches to the scene that shows every player's drawing.
func show_drawings() -> void:
	phase_timer.stop()
	phase = Phase.SHOWING
	get_tree().change_scene_to_file(DRAWINGS_SCENE)
	print("Showing ", drawings.size(), " drawings.")


func send_to_joined(data: Dictionary) -> void:
	for player in get_joined_players():
		Net.ws.send_to(int(player.connection_id), data)


# Turns every joined phone's screen white for `duration` seconds.
func flash_all(duration: float) -> void:
	send_to_joined({"type": "flash", "duration": duration})
	print("Flash sent for ", duration, "s.")


# Each player gets their own message so imposter status stays private.
func send_round_start() -> void:
	Prompt.prompt_list.shuffle()
	var prompt = Prompt.prompt_list.pick_random()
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
	print("Round started. Player data reset.")
