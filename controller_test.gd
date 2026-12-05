extends Node

func _ready() -> void:
	Net.ws.peer_connected.connect(func(id): print("connected: ", id))
	Net.ws.peer_disconnected.connect(func(id): print("disconnected: ", id))
	Net.ws.message_received.connect(func(id, data):
		print("from ", id, ": ", data)
		Net.ws.send_to(id, {"type": "prompt", "text": "Got your message: " + str(data.get("type"))})
	)
