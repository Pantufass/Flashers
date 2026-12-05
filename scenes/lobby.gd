extends Control

@export var player_slots: Array[Control] = []

@onready var start_button: TextureButton = $StartButton


func _ready() -> void:
	# GameManager drives the countdown text on this label.
	GameManager.timer_label = $TimerLabel
	GameManager.players_changed.connect(refresh_lobby)
	start_button.pressed.connect(_on_start_pressed)
	refresh_lobby()


func refresh_lobby() -> void:
	var joined := GameManager.get_joined_players()
	for i in range(player_slots.size()):
		var slot = player_slots[i]

		if i < joined.size():
			slot.set_player_name(joined[i].player_name)
			slot.show()
		else:
			slot.hide()

	# Can't start a round with nobody in it.
	start_button.disabled = joined.is_empty()
	start_button.modulate.a = 0.5 if joined.is_empty() else 1.0


func _on_start_pressed() -> void:
	GameManager.start_round()
