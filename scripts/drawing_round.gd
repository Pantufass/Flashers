extends Control

enum Stage {
	PROMPT,
	DRAWING,
	FINISHED
}

@onready var countdown_audio: AudioStreamPlayer = $CountdownAudio

var last_countdown_second: int = -1

var current_stage: Stage = Stage.PROMPT
var current_round: int = 1

var prompt_duration: float = 5.0
var round_duration: float = 5.0

const MAX_ROUNDS: int = 3


func _ready() -> void:
	current_round = GameManager.current_round

	$DrawingTimer.timeout.connect(on_timer_finished)

	start_prompt_stage()


func _process(_delta: float) -> void:
	$TimerLabel.text = str(ceili($DrawingTimer.time_left))
	update_countdown_audio($DrawingTimer.time_left)


func start_prompt_stage() -> void:
	current_stage = Stage.PROMPT

	$PageSwitch.play()
	$PromptVisuals.show()
	$DrawingVisuals.hide()

	$RoundLabel.text = "Round " + str(current_round) + " / 3"
	$TimerLabel.text = str(int(prompt_duration))

	$DrawingTimer.start(prompt_duration)

	GameManager.prompt_stage_started.emit(current_round)

	print("Prompt stage started: Round ", current_round)


func start_drawing_stage() -> void:
	current_stage = Stage.DRAWING

	$PageSwitch.play()
	$PromptVisuals.hide()
	$DrawingVisuals.show()

	round_duration = current_round * 5.0 + 2.0

	$TimerLabel.text = str(int(round_duration))
	$DrawingTimer.start(round_duration)

	GameManager.drawing_stage_started.emit(current_round)

	print("Drawing stage started: Round ", current_round)


func on_timer_finished() -> void:
	match current_stage:

		Stage.PROMPT:
			start_drawing_stage()

		Stage.DRAWING:
			GameManager.drawing_time_up.emit()

			if current_round < MAX_ROUNDS:
				current_round += 1
				GameManager.current_round = current_round
				start_prompt_stage()
			else:
				finish_gameplay()


func finish_gameplay() -> void:
	current_stage = Stage.FINISHED

	$PromptVisuals.hide()
	$DrawingVisuals.hide()

	$TimerLabel.text = "FINISHED!"

	set_process(false)

	GameManager.all_drawing_rounds_finished.emit()

	print("All drawing rounds finished!")

func update_countdown_audio(time_left: float) -> void:
	var seconds: int = ceili(time_left)

	if seconds == last_countdown_second:
		return

	last_countdown_second = seconds

	if seconds >= 1 and seconds <= 3:
	
		countdown_audio.play()
