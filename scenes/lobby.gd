extends Control

@export var player_slots: Array[Control] = []


func _ready() -> void:
	GameManager.players_changed.connect(refresh_lobby)
	refresh_lobby()


func refresh_lobby() -> void:
	for i in range(player_slots.size()):
		var slot = player_slots[i]

		if i < GameManager.players.size():
			slot.set_player_name(GameManager.players[i].player_name)
			slot.show()
		else:
			slot.hide()
