extends Node

@onready var qr_code: QRCodeRect = $QRCodeRect

func _ready() -> void:
	qr_code.data = Net.join_url.to_utf8_buffer()
	qr_code.update()
