class_name WsServer
extends Node

signal peer_connected(id: int)
signal peer_disconnected(id: int)
signal message_received(id: int, data: Dictionary)

# Application close code (4000-4999 range); the phone stops reconnecting on it.
const CLOSE_CODE_GAME_CLOSED := 4000

# Unique per run of the game. Phones compare it on reconnect, so a phone left over
# from a previous run (e.g. the game was stopped from the editor) goes back to join.
var session_id := Crypto.new().generate_random_bytes(8).hex_encode()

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

# Tells every phone the game is over, then closes their sockets.
# Peers are removed in _process once their close handshake finishes.
func close_all() -> void:
	_tcp.stop()
	broadcast({"type": "game_closed"})
	for id in _peers:
		_peers[id].close(CLOSE_CODE_GAME_CLOSED, "Game closed")

func has_peers() -> bool:
	return not _peers.is_empty()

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
					send_to(id, {"type": "hello", "session": session_id})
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
