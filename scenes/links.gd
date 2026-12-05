extends Control

@onready var qr_code: QRCodeRect = $QRCodeRect
@onready var url_label: Label = $URL

func _ready() -> void:
	qr_code.data = Net.join_url.to_utf8_buffer()
	qr_code.update()
	url_label.text = Net.join_url
