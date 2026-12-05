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

var player_name: String = ""
var is_imposter: bool = false
var connection_id: String = ""
var color: ColorEnum = ColorEnum.NONE
