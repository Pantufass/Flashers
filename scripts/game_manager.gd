extends Node

var players: Array[Player] = []
var colors: Dictionary[Color, bool] = {
	Color.RED: true,
	Color.GREEN: true,
	Color.BLUE: true,
	Color.PURPLE: true,
	Color.ORANGE: true,
	Color.PINK: true,
}

func add_player(player_name: String) -> Player:
	var new_player := Player.new()
	new_player.player_name = player_name
	players.append(new_player)

	print("Added player: ", player_name)
	print_players()
	return new_player


func remove_player(player: Player) -> void:
	if player in players:
		players.erase(player)
		print("Removed player: ", player.player_name)
		print_players()


func print_players() -> void:
	print("--- Current Players ---")
	for player in players:
		print(player.player_name)
	print("Total players: ", players.size())


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("add_player"):
		add_player("Player " + str(players.size() + 1))

	if event.is_action_pressed("remove_player"):
		if not players.is_empty():
			remove_player(players.back())


func start_round() -> void:
	clear()
	for player in players:
		add_color_to_player(player)
	set_imposter()


func add_color_to_player(player: Player) -> void:
	if players.size() > colors.size():
		print("Not enough colors for all players. Some players will not have a color assigned.")
	var color: Color = colors.keys()[randi() % colors.size()]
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
	for player in players:
		player.is_imposter = false
		player.color = Color()
	print("Round started. Player data reset.")