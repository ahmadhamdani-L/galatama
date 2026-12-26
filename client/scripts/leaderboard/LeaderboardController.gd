extends Node
## Receives server-calculated LEADERBOARD_UPDATE snapshots for display in tournament & public rooms (Phase 4).

signal leaderboard_updated(ranking_mode: String, entries: Array)

var ranking_mode: String = "heaviest_single"
var entries: Array = []


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "LEADERBOARD_UPDATE":
		ranking_mode = String(payload.get("mode", ranking_mode))
		entries = payload.get("entries", [])
		leaderboard_updated.emit(ranking_mode, entries)
