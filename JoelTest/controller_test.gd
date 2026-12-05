extends Node

func _ready() -> void:
	Net.ws.peer_connected.connect(_on_peer_connected)
	Net.ws.peer_disconnected.connect(_on_peer_disconnected)
	Net.ws.message_received.connect(_on_message_received)
	print("Phone WebSocket test ready. Open the phone page and join.")

func _on_peer_connected(id: int) -> void:
	print("Phone connected: peer ", id)

func _on_peer_disconnected(id: int) -> void:
	print("Phone disconnected: peer ", id)

func _on_message_received(id: int, data: Dictionary) -> void:
	# The phone currently uses "type" for join and "t" for drawing submissions.
	var message_type := str(data.get("type", data.get("t", "")))

	match message_type:
		"join":
			print("Join received from ", data.get("name", "<unnamed>"),
					" (playerId: ", data.get("playerId", "<missing>"), ")")
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the join message."
			})
		"submit":
			var strokes = data.get("strokes", [])
			print("Drawing received: kind=", data.get("kind", "<missing>"),
					", strokes=", strokes.size() if strokes is Array else 0)
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the drawing submission."
			})
		_:
			print("Message received from peer ", id, ": ", data)
