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

func _init(connect_id: String) -> void:
    connecion_status = ConnectionStatusEnum.CONNECTING
    player_name = ""
    is_imposter = false
    connection_id = connect_id
    color = ColorEnum.NONE

func connect_player(name: String) -> void:
    connecion_status = ConnectionStatusEnum.CONNECTED
    player_name = name
