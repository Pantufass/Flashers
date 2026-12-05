extends Node

var players: Dictionary = {}
var next_player_id: int = 0


func add_player(player_name: String) -> int:
	
	var player_id = next_player_id
	
	var new_player = PlayerData.new()
	new_player.player_name = player_name
	
	players[player_id] = new_player
	
	next_player_id += 1
	
	print("Added player: ", player_name)
	print_players()
	
	return player_id


func remove_player(player_id: int) -> void:
	
	if players.has(player_id):
		players.erase(player_id)
		
		print("Removed player ID: ", player_id)
		print_players()


func print_players() -> void:
	
	print("--- Current Players ---")
	
	for id in players:
		print(id, ": ", players[id].player_name)
	
	print("Total players: ", players.size())


func _input(event: InputEvent) -> void:
	
	if event.is_action_pressed("add_player"):
		add_player("Player " + str(next_player_id + 1))
	
	if event.is_action_pressed("remove_player"):
		if not players.is_empty():
			var last_id = players.keys().back()
			remove_player(last_id)
