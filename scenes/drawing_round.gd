extends Control

var current_round: int = 1
var round_duration: float = 10.0


func _ready() -> void:
	current_round = GameManager.current_round
	round_duration = current_round * 10.0

	$RoundLabel.text = "Round " + str(current_round) + " / 3"
	$TimerLabel.text = str(int(round_duration))

	$DrawingTimer.timeout.connect(on_timer_finished)
	$DrawingTimer.start(round_duration)


func _process(_delta: float) -> void:
	$TimerLabel.text = str(ceili($DrawingTimer.time_left))


func on_timer_finished() -> void:
	$TimerLabel.text = "TIME'S UP!"

	GameManager.drawing_time_up.emit()

	print("Drawing time is up!")
	set_process(false)
