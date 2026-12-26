extends Node
## Tracks server-controlled tournament lifecycle state and remaining session countdown (Phase 4).

signal tournament_state_changed(state: String, remaining_sec: int)

var state: String = "WAITING"
var remaining_seconds: int = 0


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "TOURNAMENT_STATE":
		state = String(payload.get("state", state))
		remaining_seconds = int(payload.get("remaining_sec", remaining_seconds))
		tournament_state_changed.emit(state, remaining_seconds)
