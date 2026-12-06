extends Control

@export var player_slots: Array[PlayerSlot] = []
@export var player_avatars: Dictionary[Texture2D, bool] = {}
@onready var start_button: TextureButton = $StartButton


func _ready() -> void:
	GameManager.players_changed.connect(refresh_lobby)
	start_button.pressed.connect(_on_start_pressed)
	refresh_lobby()
	for slot in player_slots:
		slot.hide()
	for avatar in player_avatars.keys():
		player_avatars[avatar] = true


func refresh_lobby() -> void:
	var joined := GameManager.get_joined_players()
	for i in range(player_slots.size()):
		var slot = player_slots[i]

		var avatar = player_avatars.keys()[randi() % player_avatars.size()]
		while not player_avatars[avatar]:
			i += 1
			avatar = player_avatars.keys()[i % player_avatars.size()]
		if i < joined.size():
			slot.set_player_name(joined[i].player_name)
			slot.set_avatar(avatar)
			slot.show()
		else:
			slot.hide()

	# Can't start a round with nobody in it.
	start_button.disabled = joined.is_empty()
	start_button.modulate.a = 0.5 if joined.is_empty() else 1.0


func _on_start_pressed() -> void:
	GameManager.start_game()
