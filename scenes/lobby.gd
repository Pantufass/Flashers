extends Control

@export var player_slots: Array[PlayerSlot] = []
# Avatars to hand out; the value is whether it's still free.
@export var player_avatars: Dictionary[Texture2D, bool] = {}
@onready var start_button: TextureButton = $StartButton


func _ready() -> void:
	GameManager.players_changed.connect(refresh_lobby)
	start_button.pressed.connect(_on_start_pressed)
	refresh_lobby()


func refresh_lobby(_changed: Player = null) -> void:
	var joined := GameManager.get_joined_players()

	for avatar in player_avatars:
		player_avatars[avatar] = true
	for player in joined:
		if player.has_avatar() and player_avatars.has(player.get_avatar()):
			player_avatars[player.get_avatar()] = false

	for i in range(player_slots.size()):
		var slot := player_slots[i]
		if i < joined.size():
			var player := joined[i]
			if not player.has_avatar():
				player.set_avatar(give_avatar())
			slot.set_player(player)
			slot.show()
		else:
			slot.hide()

	start_button.disabled = joined.is_empty()
	start_button.modulate.a = 0.5 if joined.is_empty() else 1.0


func give_avatar() -> Texture2D:
	if player_avatars.is_empty():
		return null
	var free: Array = player_avatars.keys().filter(func(a): return player_avatars[a])
	var avatar: Texture2D = (free if not free.is_empty() else player_avatars.keys()).pick_random()
	player_avatars[avatar] = false
	return avatar


func _on_start_pressed() -> void:
	GameManager.start_game()
