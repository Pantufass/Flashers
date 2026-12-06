extends Node
signal players_changed(player: Player)
signal reveal_started
signal drawing_started
signal drawing_ended

signal drawing_time_up
signal prompt_stage_started(round_number: int)
signal drawing_stage_started(round_number: int)
signal all_drawing_rounds_finished

var current_round: int = 1

enum Phase { LOBBY, REVEAL, DRAWING, DRAWING_DONE, SHOWING }

const DRAWING_ROUND_SCENE := "res://scenes/drawing_round.tscn"
const SUBMIT_GRACE_SECONDS := 1.0
const DRAWINGS_SCENE := "res://scenes/drawings_reveal.tscn"
const LOBBY_SCENE := "res://scenes/main_menu.tscn"
# How long an imposter's flash blinds every phone.
const IMPOSTER_FLASH_SECONDS := 1.5

var phase := Phase.LOBBY
var grace_timer := Timer.new()

# {"prompt": String, "strokes": Array, "artists": Array, "artist_colors": Array}.
# Strokes are the phones' {c: colour, w: width, p: [x, y, ...]} in a 1000x750 space;
# artists are the peer ids who drew on it, in round order, and artist_colors the

var drawings: Array[Dictionary] = []
# The players this game started with, by peer id, in a random order that sets who gets which drawing.
var game_order: Array[int] = []
var game_players: Dictionary[int, Player] = {}
# For each round: peer id -> index of the drawing that player works on.
var assignments: Array[Dictionary] = []
# Offset into game_order used for each round's handout; no two rounds share one,
# so nobody gets a drawing they've already drawn on.
var used_shifts: Array[int] = []
# For each round: peer id -> Player.ColorEnum that player draws with. Colours are re-rolled
# every round, and a drawing can arrive after the next round's re-roll, so it's kept per round.
var round_colors: Array[Dictionary] = []
# For each round: peer ids that have sent their part.
var submitted: Array[Dictionary] = []
# Round whose drawing stage ran last. Drawings sent when its time runs out arrive after the
# next prompt stage has already started, so they're filed under this, not current_round.
var drawing_round_number := 0
# Imposters (by peer id) who already used their flash this drawing stage: one flash each per round.
var flashes_used: Dictionary[int, bool] = {}

# key: number of players, value: number of imposters for that player count.
var imposter_count: Dictionary[int, int] = {3: 1, 4: 1, 5: 2, 6: 2}

var MAX_PLAYERS: int = 6
var players: Dictionary[int, Player] = {}
var colors: Dictionary[Player.ColorEnum, bool] = {
	Player.ColorEnum.RED: true,
	Player.ColorEnum.GREEN: true,
	Player.ColorEnum.BLUE: true,
	Player.ColorEnum.PURPLE: true,
	Player.ColorEnum.ORANGE: true,
	Player.ColorEnum.PINK: true,
}

func _ready() -> void:
	Net.ws.peer_connected.connect(_on_peer_connected)
	Net.ws.peer_disconnected.connect(_on_peer_disconnected)
	Net.ws.message_received.connect(_on_message_received)
	grace_timer.one_shot = true
	grace_timer.timeout.connect(show_drawings)
	add_child(grace_timer)
	prompt_stage_started.connect(_on_prompt_stage_started)
	drawing_stage_started.connect(_on_drawing_stage_started)
	drawing_time_up.connect(_on_drawing_time_up)
	all_drawing_rounds_finished.connect(_on_all_rounds_finished)

#Connection

func _on_peer_connected(id: int) -> void:
	print("Phone connected: peer ", id)
	players[id] = Player.new(str(id))

func _on_peer_disconnected(id: int) -> void:
	print("Phone disconnected: peer ", id)
	var player: Player = players.get(id)
	players.erase(id)
	players_changed.emit(player)

func _on_message_received(id: int, data: Dictionary) -> void:
	# The phone currently uses "type" for join and "t" for drawing submissions.
	var message_type := str(data.get("type", data.get("t", "")))

	match message_type:
		"join":
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the join message."
			})
			add_player(id, data.get("name", "<unnamed>"))
			print("Join received from ", data.get("name", "<unnamed>"),
					" (playerId: ", data.get("playerId", "<missing>"), ")")
		"submit":
			var strokes = data.get("strokes", [])
			print("Drawing received: kind=", data.get("kind", "<missing>"),
					", strokes=", strokes.size() if strokes is Array else 0)
			store_drawing(id, strokes if strokes is Array else [])
			Net.ws.send_to(id, {
				"type": "test_ack",
				"message": "Godot received the drawing submission."
			})
		"flash":
			imposter_flash(id)
		_:
			print("Message received from peer ", id, ": ", data)


func add_player(player_id: int, player_name: String) -> Player:
	# Phones that connected but haven't joined don't take a seat, and neither does this one yet.
	if get_joined_players().size() >= MAX_PLAYERS:
		print("Cannot add player: Maximum number of players reached.")
		return null
	if player_id in players:
		players[player_id].connect_player(player_name)
		print("Added player: ", player_name)
		print_players()
		players_changed.emit(players[player_id])
		return players[player_id]
	print("Player ID ", player_id, " not found in players dictionary.")
	return null


func remove_player(player: Player) -> void:
	var player_id = players.find_key(player)
	if player_id != null:
		players.erase(player_id)
		print("Removed player: ", player.player_name)
		print_players()

		players_changed.emit(player)


# Players who have sent their name, in join order.
func get_joined_players() -> Array[Player]:
	var joined: Array[Player] = []
	for player in players.values():
		if player.connecion_status == Player.ConnectionStatusEnum.CONNECTED:
			joined.append(player)
	return joined


func print_players() -> void:
	print("--- Current Players ---")
	for player in players.values():
		if player.connecion_status == Player.ConnectionStatusEnum.CONNECTED:
			print("Player ID: ", player.connection_id, ", Name: ", player.player_name)
	print("Total players: ", players.size())


func _input(event: InputEvent) -> void:
	if(event.is_action_pressed("next")):
		start_game()


# Lobby Start: the imposter stays the same for every round of the game; colours are
# handed out again at the start of each round. The DrawingRound scene then runs the
# rounds and signals each stage.
func start_game() -> void:
	if phase != Phase.LOBBY and phase != Phase.SHOWING:
		return
	clear()
	var joined := get_joined_players()
	set_imposter()

	game_order.clear()
	game_players.clear()
	for player in joined:
		var id := int(player.connection_id)
		game_order.append(id)
		game_players[id] = player
	game_order.shuffle()

	# Each player starts a drawing with its own prompt (prompts repeat only if there are too few).
	var prompts := Prompt.prompt_list.duplicate()
	prompts.shuffle()
	drawings.clear()
	for i in game_order.size():
		var prompt := str(prompts[i % prompts.size()]) if not prompts.is_empty() else ""
		drawings.append({"prompt": prompt, "strokes": [], "artists": [], "artist_colors": []})

	assignments.clear()
	round_colors.clear()
	used_shifts.clear()
	submitted.clear()
	drawing_round_number = 0
	current_round = 1
	phase = Phase.REVEAL
	get_tree().change_scene_to_file(DRAWING_ROUND_SCENE)


# Prompt stage: gives everyone a new random colour, hands out the drawings for this round
# and shows each player the prompt of the drawing they got (or that they're the imposter).
func _on_prompt_stage_started(round_number: int) -> void:
	phase = Phase.REVEAL
	var assignment := _hand_out_drawings(round_number)
	assignments.resize(round_number)
	assignments[round_number - 1] = assignment
	round_colors.resize(round_number)
	round_colors[round_number - 1] = _assign_round_colors()
	submitted.resize(round_number)
	submitted[round_number - 1] = {}
	for id in assignment:
		var drawing: Dictionary = drawings[assignment[id]]
		send_round_start(id, drawing["prompt"])
	reveal_started.emit()
	print("Round ", round_number, " handout (peer -> drawing): ", assignment)


# Frees every colour and gives each game player a random one (no two the same).
# Returns peer id -> Player.ColorEnum for this round.
func _assign_round_colors() -> Dictionary:
	for color in colors:
		colors[color] = true
	var result := {}
	for id in game_order:
		var player: Player = game_players[id]
		add_color_to_player(player)
		result[id] = player.color
	return result


# Round 1: everyone gets their own drawing. Later rounds: everyone gets a drawing they
# haven't drawn on yet, by shifting game_order by an offset no earlier round used.
func _hand_out_drawings(round_number: int) -> Dictionary:
	var count := game_order.size()
	var shift := 0
	if round_number > 1 and count > 1:
		var unused: Array = range(1, count).filter(func(s): return not used_shifts.has(s))
		if unused.is_empty():
			# Fewer players than rounds: someone has to get a drawing they've drawn on before.
			unused = range(1, count)
		shift = unused.pick_random()
	used_shifts.append(shift)

	var assignment := {}
	for i in count:
		assignment[game_order[i]] = (i + shift) % count
	return assignment


# Drawing stage: every phone opens the canvas with the drawing it got so far underneath.
func _on_drawing_stage_started(round_number: int) -> void:
	phase = Phase.DRAWING
	drawing_round_number = round_number
	flashes_used.clear()
	var assignment: Dictionary = assignments[round_number - 1]
	for id in assignment:
		var drawing: Dictionary = drawings[assignment[id]]
		Net.ws.send_to(id, {"type": "draw_start", "base": drawing["strokes"]})
	drawing_started.emit()
	print("Round ", round_number, " drawing started.")


# Drawing time is up: phones that haven't pressed Done send what they have right away.
func _on_drawing_time_up() -> void:
	if phase != Phase.DRAWING:
		return
	send_to_joined({"type": "draw_end"})
	phase = Phase.DRAWING_DONE
	drawing_ended.emit()
	print("Round ", drawing_round_number, " drawing ended.")


# The last round's time is up: wait for its drawings, then show them.
func _on_all_rounds_finished() -> void:
	phase = Phase.DRAWING_DONE
	if all_drawings_in():
		show_drawings()
	else:
		grace_timer.start(SUBMIT_GRACE_SECONDS)


# Adds a phone's strokes to the drawing it had this round (one part per player per round).
func store_drawing(id: int, strokes: Array) -> void:
	if drawing_round_number < 1 or phase == Phase.LOBBY or phase == Phase.SHOWING:
		return
	var assignment: Dictionary = assignments[drawing_round_number - 1]
	var round_submitted: Dictionary = submitted[drawing_round_number - 1]
	if not assignment.has(id) or round_submitted.has(id):
		return
	round_submitted[id] = true
	var drawing: Dictionary = drawings[assignment[id]]
	drawing["strokes"].append_array(strokes)
	drawing["artists"].append(id)
	drawing["artist_colors"].append(round_colors[drawing_round_number - 1].get(id, Player.ColorEnum.NONE))
	# Only true after the final round; between rounds the next prompt stage has already started.
	if phase == Phase.DRAWING_DONE and all_drawings_in():
		show_drawings()


func all_drawings_in() -> bool:
	if drawing_round_number < 1:
		return true
	var round_submitted: Dictionary = submitted[drawing_round_number - 1]
	for id in assignments[drawing_round_number - 1]:
		if players.has(id) and not round_submitted.has(id):
			return false
	return true


func show_drawings() -> void:
	if phase != Phase.DRAWING_DONE:
		return
	grace_timer.stop()
	phase = Phase.SHOWING
	get_tree().change_scene_to_file(DRAWINGS_SCENE)
	print("Showing ", drawings.size(), " drawings.")


# Reveal's "Back to lobby": phones go back to waiting and the main menu shows who's in.
func return_to_lobby() -> void:
	if phase != Phase.SHOWING:
		return
	phase = Phase.LOBBY
	send_to_joined({"type": "lobby"})
	get_tree().change_scene_to_file(LOBBY_SCENE)
	print("Back to the lobby.")


func send_to_joined(data: Dictionary) -> void:
	for player in get_joined_players():
		Net.ws.send_to(int(player.connection_id), data)


func flash_all(duration: float) -> void:
	send_to_joined({"type": "flash", "duration": duration})
	print("Flash sent for ", duration, "s.")


# An imposter pressed Flash on their phone: every joined phone goes white for a moment,
# the imposter's own included, so the flash doesn't give away who sent it.
# Ignored outside the drawing stage, from non-imposters, and after their one flash this round.
func imposter_flash(id: int) -> void:
	var player: Player = players.get(id)
	if phase != Phase.DRAWING or player == null or not player.is_imposter or flashes_used.has(id):
		return
	flashes_used[id] = true
	print(player.player_name, " used their flash.")
	flash_all(IMPOSTER_FLASH_SECONDS)


func send_round_start(player_id: int, prompt: String) -> void:
	var player: Player = players.get(player_id)
	if player == null or player.connecion_status != Player.ConnectionStatusEnum.CONNECTED:
		return
	Net.ws.send_to(player_id, {
		"type": "round_start",
		"color": Player.ColorEnum.keys()[player.color].to_lower(),
		"is_imposter": player.is_imposter,
		# The imposter must not know the prompt, so it isn't sent to them at all.
		"prompt": "" if player.is_imposter else prompt,
	})


func add_color_to_player(player: Player) -> void:
	var available: Array = colors.keys().filter(func(c): return colors[c])
	if available.is_empty():
		print("Not enough colors for all players.")
		return
	var color: Player.ColorEnum = available.pick_random()
	colors[color] = false
	player.color = color
	print("Assigned color ", player.color, " to player ", player.player_name)


func set_imposter() -> void:
	var joined := get_joined_players()
	if joined.is_empty():
		print("No players available to set as imposter.")
		return
	var count: int = imposter_count.get(joined.size(), 1)
	var candidates := joined.duplicate()
	candidates.shuffle()
	var names := PackedStringArray()
	for imposter in candidates.slice(0, count):
		imposter.is_imposter = true
		names.append(imposter.player_name)
	print("Imposters: ", ", ".join(names))

func clear() -> void:
	for player in players.values():
		player.is_imposter = false
		player.color = Player.ColorEnum.NONE
	for color in colors:
		colors[color] = true
	print("New game. Player data reset.")
