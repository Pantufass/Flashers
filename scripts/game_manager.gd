extends Node
signal players_changed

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
	
#Connection

func _on_peer_connected(id: int) -> void:
	print("Phone connected: peer ", id)
	players[id] = Player.new(str(id))

func _on_peer_disconnected(id: int) -> void:
	print("Phone disconnected: peer ", id)
	players.erase(id)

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
		
		return players[player_id]
	print("Player ID ", player_id, " not found in players dictionary.")
	return null


func remove_player(player: Player) -> void:
	if player in players:
		players.erase(player)
		print("Removed player: ", player.player_name)
		print_players()

		players_changed.emit()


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
	for player in players.values():
		add_color_to_player(player)
	set_imposter()


func add_color_to_player(player: Player) -> void:
	if players.size() > colors.size():
		print("Not enough colors for all players.")
	var color: Player.ColorEnum = colors.keys()[randi() % colors.size()]
	while not colors[color] and colors.size() > 0 and players.size() <= colors.size():
		color = colors.keys()[randi() % colors.size()]
	player.color = color
	print("Assigned color ", player.color, " to player ", player.player_name)


func set_imposter() -> void:
	if players.size() == 0:
		print("No players available to set as imposter.")
	else:
		var imposter_index = randi() % players.size()
		players[imposter_index].is_imposter = true
		print("Player ", players[imposter_index].player_name, " is the imposter.")


func clear() -> void:
	for player in players.values():
		player.is_imposter = false
		player.color = Player.ColorEnum.NONE
	print("Round started. Player data reset.")
