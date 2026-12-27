extends Node
## Strictly validated 22-state Galatama fishing lifecycle state machine.
## Preserves backward-compatible enum aliases while enforcing valid state transitions
## so invalid jumps are rejected and observable via signal.

enum State {
	IDLE,
	SEATED_READY,
	BAIT_PREPARATION,
	ATTACHING_BAIT,
	CASTING_PREPARE,
	CASTING_RELEASE,
	WAITING_FOR_BITE,
	BOBBER_NIBBLE,
	BITE_DETECTED,
	HOOK_SETTING,
	HOOKED,
	FISH_FIGHT,
	LANDING_APPROACH,
	LANDING_NET,
	FISH_LANDING,
	LANDING_VALIDATION,
	WEIGHED,
	CAUGHT,
	LOST_FISH,
	MISSED_BITE,
	FOUL_HOOK,
	CANCELLED,
	# Backward-compatible aliases for existing client controllers
	PREPARING_BAIT = BAIT_PREPARATION,
	CASTING = CASTING_RELEASE,
	WAITING_BITE = WAITING_FOR_BITE,
	BITING = BITE_DETECTED,
	HOOKING = HOOK_SETTING,
	FIGHTING = FISH_FIGHT,
	LANDING = FISH_LANDING,
	WEIGHING_VALIDATION = LANDING_VALIDATION,
}

const VALID_TRANSITIONS := {
	State.IDLE: [State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT, State.WAITING_FOR_BITE, State.CANCELLED],
	State.SEATED_READY: [State.IDLE, State.BAIT_PREPARATION, State.ATTACHING_BAIT, State.CASTING_PREPARE, State.CASTING_RELEASE, State.WAITING_FOR_BITE, State.CANCELLED],
	State.BAIT_PREPARATION: [State.IDLE, State.SEATED_READY, State.ATTACHING_BAIT, State.CANCELLED],
	State.ATTACHING_BAIT: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.CASTING_PREPARE, State.CANCELLED],
	State.CASTING_PREPARE: [State.IDLE, State.SEATED_READY, State.CASTING_RELEASE, State.WAITING_FOR_BITE, State.CANCELLED],
	State.CASTING_RELEASE: [State.IDLE, State.SEATED_READY, State.WAITING_FOR_BITE, State.CANCELLED],
	State.WAITING_FOR_BITE: [State.IDLE, State.SEATED_READY, State.BOBBER_NIBBLE, State.BITE_DETECTED, State.HOOK_SETTING, State.MISSED_BITE, State.LOST_FISH, State.CANCELLED],
	State.BOBBER_NIBBLE: [State.IDLE, State.SEATED_READY, State.WAITING_FOR_BITE, State.BITE_DETECTED, State.HOOK_SETTING, State.MISSED_BITE, State.CANCELLED],
	State.BITE_DETECTED: [State.IDLE, State.SEATED_READY, State.HOOK_SETTING, State.HOOKED, State.FISH_FIGHT, State.MISSED_BITE, State.LOST_FISH, State.CANCELLED],
	State.HOOK_SETTING: [State.IDLE, State.SEATED_READY, State.HOOKED, State.FISH_FIGHT, State.MISSED_BITE, State.LOST_FISH, State.CANCELLED],
	State.HOOKED: [State.IDLE, State.SEATED_READY, State.FISH_FIGHT, State.LOST_FISH, State.CANCELLED],
	State.FISH_FIGHT: [State.IDLE, State.SEATED_READY, State.LANDING_APPROACH, State.LANDING_NET, State.FISH_LANDING, State.LANDING_VALIDATION, State.LOST_FISH, State.FOUL_HOOK, State.CANCELLED],
	State.LANDING_APPROACH: [State.IDLE, State.SEATED_READY, State.FISH_FIGHT, State.LANDING_NET, State.FISH_LANDING, State.LANDING_VALIDATION, State.LOST_FISH, State.CANCELLED],
	State.LANDING_NET: [State.IDLE, State.SEATED_READY, State.FISH_LANDING, State.LANDING_VALIDATION, State.LOST_FISH, State.FOUL_HOOK],
	State.FISH_LANDING: [State.IDLE, State.SEATED_READY, State.LANDING_VALIDATION, State.WEIGHED, State.CAUGHT, State.FOUL_HOOK, State.LOST_FISH],
	State.LANDING_VALIDATION: [State.IDLE, State.SEATED_READY, State.WEIGHED, State.CAUGHT, State.FOUL_HOOK, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
	State.WEIGHED: [State.IDLE, State.SEATED_READY, State.CAUGHT, State.FOUL_HOOK, State.BAIT_PREPARATION],
	State.CAUGHT: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
	State.LOST_FISH: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
	State.MISSED_BITE: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
	State.FOUL_HOOK: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
	State.CANCELLED: [State.IDLE, State.SEATED_READY, State.BAIT_PREPARATION, State.ATTACHING_BAIT],
}

signal state_changed(previous_state: State, new_state: State)
signal transition_rejected(from_state: State, attempted_state: State)

var current_state: State = State.IDLE
var rejected_transition_count: int = 0


func can_transition_to(next_state: State) -> bool:
	if next_state == current_state:
		return true
	var allowed: Array = VALID_TRANSITIONS.get(current_state, [])
	return next_state in allowed


func transition_to(next_state: State) -> bool:
	if next_state == current_state:
		return true
	if not can_transition_to(next_state):
		rejected_transition_count += 1
		transition_rejected.emit(current_state, next_state)
		return false
	var prev := current_state
	current_state = next_state
	state_changed.emit(prev, next_state)
	return true


## Hard reset reserved exclusively for disconnect, room exit, or server state reconciliation.
func force_state(next_state: State) -> void:
	if next_state == current_state:
		return
	var prev := current_state
	current_state = next_state
	state_changed.emit(prev, next_state)


func state_name_str(st: State = current_state) -> String:
	match st:
		State.IDLE: return "IDLE"
		State.SEATED_READY: return "SEATED_READY"
		State.BAIT_PREPARATION: return "BAIT_PREPARATION"
		State.ATTACHING_BAIT: return "ATTACHING_BAIT"
		State.CASTING_PREPARE: return "CASTING_PREPARE"
		State.CASTING_RELEASE: return "CASTING_RELEASE"
		State.WAITING_FOR_BITE: return "WAITING_FOR_BITE"
		State.BOBBER_NIBBLE: return "BOBBER_NIBBLE"
		State.BITE_DETECTED: return "BITE_DETECTED"
		State.HOOK_SETTING: return "HOOK_SETTING"
		State.HOOKED: return "HOOKED"
		State.FISH_FIGHT: return "FISH_FIGHT"
		State.LANDING_APPROACH: return "LANDING_APPROACH"
		State.LANDING_NET: return "LANDING_NET"
		State.FISH_LANDING: return "FISH_LANDING"
		State.LANDING_VALIDATION: return "LANDING_VALIDATION"
		State.WEIGHED: return "WEIGHED"
		State.CAUGHT: return "CAUGHT"
		State.LOST_FISH: return "LOST_FISH"
		State.MISSED_BITE: return "MISSED_BITE"
		State.FOUL_HOOK: return "FOUL_HOOK"
		State.CANCELLED: return "CANCELLED"
		_: return "UNKNOWN"
