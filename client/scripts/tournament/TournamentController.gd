extends Node
## Tracks server-controlled tournament lifecycle state, remaining session countdown, proportional prize tier, and final Galatama podium results.

signal tournament_state_changed(state: String, remaining_sec: int)
signal tournament_ended(results: Array, categories: Dictionary)

var state: String = "WAITING"
var remaining_seconds: int = 0
var prize_tier: String = "mini_match"
var prize_tier_label: String = ""
var participant_count: int = 0
var last_results: Array = []
var last_categories: Dictionary = {}


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "TOURNAMENT_STATE":
		state = String(payload.get("state", state))
		remaining_seconds = int(payload.get("remaining_sec", remaining_seconds))
		if payload.has("prize_tier"):
			prize_tier = String(payload.get("prize_tier", prize_tier))
		if payload.has("prize_tier_label"):
			prize_tier_label = String(payload.get("prize_tier_label", prize_tier_label))
		if payload.has("participant_count"):
			participant_count = int(payload.get("participant_count", participant_count))
		tournament_state_changed.emit(state, remaining_seconds)
		if state == "ENDING" and typeof(payload.get("results")) == TYPE_ARRAY:
			last_results = payload["results"]
			if typeof(payload.get("categories")) == TYPE_DICTIONARY:
				last_categories = payload["categories"]
			tournament_ended.emit(last_results, last_categories)
