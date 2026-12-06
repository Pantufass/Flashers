extends Control
class_name PlayerSlot

@export var avatar_texture: Texture2D


func _ready() -> void:
	if avatar_texture != null:
		set_avatar(avatar_texture)


func set_player_name(new_name: String) -> void:
	$PlayerName.text = new_name


func set_avatar(new_avatar: Texture2D) -> void:
	$Avatar.texture = new_avatar
