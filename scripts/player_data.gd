extends RefCounted
class_name Player

enum ColorEnum {
	NONE,
	RED,
	GREEN,
	BLUE,
	PURPLE,
	ORANGE,
	PINK,
	YELLOW,
	CYAN,
}

enum ConnectionStatusEnum {
	DISCONNECTED,
	CONNECTING,
	CONNECTED,
}

var connecion_status : ConnectionStatusEnum = ConnectionStatusEnum.DISCONNECTED
var player_name: String = ""
var is_imposter: bool = false
var connection_id: String = ""
var color: ColorEnum = ColorEnum.NONE
# Lobby avatar, picked the first time the player shows up there and kept from then on.
var player_icon : Texture2D = null
var believed_imposter_id : String = ""
var imposter_votes: int = 0

func _init(connect_id: String) -> void:
	connecion_status = ConnectionStatusEnum.CONNECTING
	player_name = ""
	is_imposter = false
	connection_id = connect_id
	color = ColorEnum.NONE

func connect_player(new_name: String) -> void:
	connecion_status = ConnectionStatusEnum.CONNECTED
	player_name = new_name


func has_avatar() -> bool:
	return player_icon != null


func get_avatar() -> Texture2D:
	return player_icon


func set_avatar(new_avatar: Texture2D) -> void:
	player_icon = new_avatar


func vote_for(voted_player_id: String) -> void:
	believed_imposter_id = voted_player_id

func be_voted() -> void:
	imposter_votes += 1