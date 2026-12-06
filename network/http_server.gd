class_name HttpServer
extends Node

var _server := TCPServer.new()
var _clients: Array[StreamPeerTCP] = []
var _buffers := {}
const ROOT := "res://phone/"
const MIME := {"html": "text/html", "js": "text/javascript", "css": "text/css", "png": "image/png"}

func start(port: int) -> Error:
	return _server.listen(port)

func _process(_d: float) -> void:
	while _server.is_connection_available():
		var c := _server.take_connection()
		_clients.append(c)
		_buffers[c] = PackedByteArray()
	for c in _clients.duplicate():
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_drop(c)
			continue
		var n = c.get_available_bytes()
		if n > 0:
			_buffers[c].append_array(c.get_data(n)[1])
			var req: String = _buffers[c].get_string_from_utf8()
			if req.contains("\r\n\r\n"):
				_respond(c, req)
				_drop(c)

func _respond(c: StreamPeerTCP, req: String) -> void:
	var path := req.split(" ")[1].split("?")[0]
	if path == "/":
		path = "/phone_client.html"
	var file := ROOT + path.trim_prefix("/")
	if path.contains("..") or not FileAccess.file_exists(file):
		c.put_data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer())
		return
	var body := FileAccess.get_file_as_bytes(file)
	var mime: String = MIME.get(file.get_extension(), "application/octet-stream")
	var head := "HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [mime, body.size()]
	c.put_data(head.to_utf8_buffer())
	c.put_data(body)

func _drop(c: StreamPeerTCP) -> void:
	c.disconnect_from_host()
	_clients.erase(c)
	_buffers.erase(c)
