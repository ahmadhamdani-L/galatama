extends Node
## Receives server-calculated LEADERBOARD_UPDATE snapshots and authentic Galatama categories
## (Induk C1/C2/C3, Total Wilayah A & Wilayah B, and Ikan Berpita Jackpot winners).

signal leaderboard_updated(ranking_mode: String, entries: Array)
signal categories_updated(categories: Dictionary)

var ranking_mode: String = "heaviest_single"
var entries: Array = []
var categories: Dictionary = {}


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "LEADERBOARD_UPDATE":
		ranking_mode = String(payload.get("mode", ranking_mode))
		entries = payload.get("entries", [])
		if typeof(payload.get("categories")) == TYPE_DICTIONARY:
			categories = payload["categories"]
			categories_updated.emit(categories)
		leaderboard_updated.emit(ranking_mode, entries)
	elif msg_type == "ROOM_SNAPSHOT":
		if typeof(payload.get("leaderboard")) == TYPE_ARRAY:
			entries = payload["leaderboard"]
		if typeof(payload.get("leaderboard_categories")) == TYPE_DICTIONARY:
			categories = payload["leaderboard_categories"]
			categories_updated.emit(categories)
		if not entries.is_empty():
			leaderboard_updated.emit(ranking_mode, entries)
