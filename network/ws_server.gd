class_name WsServer
extends Node

signal peer_connected(id: int)
signal peer_disconnected(id: int)
signal message_received(id: int, data: Dictionary)

var _tcp := TCPServer.new()
var _peers := {}          # id -> WebSocketPeer
var _opened := {}         # id -> bool (handshake done)
var _next_id := 1

func start(port: int) -> Error:
	return _tcp.listen(port)

func send_to(id: int, data: Dictionary) -> void:
	if _peers.has(id) and _peers[id].get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peers[id].send_text(JSON.stringify(data))

func broadcast(data: Dictionary) -> void:
	for id in _peers:
		send_to(id, data)

func _process(_d: float) -> void:
	while _tcp.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1024 * 1024
		ws.accept_stream(_tcp.take_connection())
		_peers[_next_id] = ws
		_opened[_next_id] = false
		_next_id += 1

	for id in _peers.keys():
		var ws: WebSocketPeer = _peers[id]
		ws.poll()
		match ws.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				if not _opened[id]:
					_opened[id] = true
					peer_connected.emit(id)
				while ws.get_available_packet_count() > 0:
					var parsed = JSON.parse_string(ws.get_packet().get_string_from_utf8())
					if parsed is Dictionary:
						message_received.emit(id, parsed)
			WebSocketPeer.STATE_CLOSED:
				if _opened[id]:
					peer_disconnected.emit(id)
				_peers.erase(id)
				_opened.erase(id)
