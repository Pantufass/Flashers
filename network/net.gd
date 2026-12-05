extends Node

const HTTP_PORT := 8080
const WS_PORT := 9080

var http := HttpServer.new()
var ws := WsServer.new()
var join_url := ""

func _ready() -> void:
	add_child(http)
	add_child(ws)
	http.start(HTTP_PORT)
	ws.start(WS_PORT)
	join_url = "http://%s:%d" % [_lan_ip(), HTTP_PORT]
	print("Players join at ", join_url)

func _lan_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10."):
			return a
		if a.begins_with("172."):
			var second := int(a.split(".")[1])
			if second >= 16 and second <= 31:
				return a
	return "127.0.0.1"
