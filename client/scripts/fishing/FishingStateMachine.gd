extends Node
class_name FishingStateMachine
## Client-side state machine reflecting all authentic Galatama fishing flow stages.

enum State {
	IDLE,
	SEATED_READY,
	PREPARING_BAIT,
	ATTACHING_BAIT,
	CASTING,
	WAITING_BITE,
	BITING,
	HOOKING,
	FIGHTING,
	LANDING,
	WEIGHING_VALIDATION,
}

signal state_changed(previous_state: State, new_state: State)

var current_state: State = State.IDLE


func transition_to(next_state: State) -> void:
	if current_state == next_state:
		return
	var prev := current_state
	current_state = next_state
	state_changed.emit(prev, current_state)
