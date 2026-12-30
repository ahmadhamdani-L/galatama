extends Node
## Tracks server-controlled tournament lifecycle state, multi-stage Qualifier -> Grand Final bracket,
## dual official Galatama awards, and real-time 5v5 Clan War scoreboards.

signal tournament_state_changed(state: String, remaining_sec: int)
signal tournament_ended(results: Array, categories: Dictionary)
signal bracket_stage_changed(stage: String, finalist_ids: Array, eliminated_ids: Array)
signal clan_war_state_updated(cw_state: Dictionary)

var state: String = "WAITING"
var remaining_seconds: int = 0
var prize_tier: String = "mini_match"
var prize_tier_label: String = ""
var participant_count: int = 0
var bracket_mode: bool = false
var bracket_stage: String = ""
var finalist_ids: Array = []
var dual_awards: Dictionary = {}
var clan_war_state: Dictionary = {}
var last_results: Array = []
var last_categories: Dictionary = {}


func _ready() -> void:
	NetworkManager.message_received.connect(_on_ws_message)


func reset_session() -> void:
	state = "WAITING"
	remaining_seconds = 0
	bracket_mode = false
	bracket_stage = ""
	finalist_ids.clear()
	dual_awards.clear()
	clan_war_state.clear()


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "ROOM_SNAPSHOT":
		if typeof(payload.get("clan_war")) == TYPE_DICTIONARY and not (payload["clan_war"] as Dictionary).is_empty():
			clan_war_state = payload["clan_war"]
			clan_war_state_updated.emit(clan_war_state)
		else:
			clan_war_state.clear()
		if typeof(payload.get("bracket")) == TYPE_DICTIONARY and bool(payload["bracket"].get("enabled", false)):
			bracket_mode = true
			bracket_stage = String(payload["bracket"].get("stage", "QUALIFIER"))
			finalist_ids = payload["bracket"].get("finalist_ids", []) if typeof(payload["bracket"].get("finalist_ids")) == TYPE_ARRAY else []
		else:
			bracket_mode = false
			bracket_stage = ""
			finalist_ids.clear()
	elif msg_type == "CLAN_WAR_STATE":
		clan_war_state = payload
		remaining_seconds = int(payload.get("remaining_sec", remaining_seconds))
		clan_war_state_updated.emit(clan_war_state)
		if String(payload.get("state", "")) == "ENDING" and InventoryController != null and not AuthenticationManager.access_token.is_empty():
			InventoryController.fetch_inventory()
	elif msg_type == "TOURNAMENT_STAGE_UPDATE":
		bracket_mode = true
		bracket_stage = String(payload.get("stage", "FINAL"))
		remaining_seconds = int(payload.get("remaining_sec", remaining_seconds))
		finalist_ids = payload.get("finalist_ids", []) if typeof(payload.get("finalist_ids")) == TYPE_ARRAY else []
		var elim: Array = payload.get("eliminated_ids", []) if typeof(payload.get("eliminated_ids")) == TYPE_ARRAY else []
		bracket_stage_changed.emit(bracket_stage, finalist_ids, elim)
		tournament_state_changed.emit(state, remaining_seconds)
	elif msg_type == "TOURNAMENT_STATE":
		state = String(payload.get("state", state))
		remaining_seconds = int(payload.get("remaining_sec", remaining_seconds))
		if payload.has("prize_tier"):
			prize_tier = String(payload.get("prize_tier", prize_tier))
		if payload.has("prize_tier_label"):
			prize_tier_label = String(payload.get("prize_tier_label", prize_tier_label))
		if payload.has("participant_count"):
			participant_count = int(payload.get("participant_count", participant_count))
		if payload.has("bracket_mode"):
			bracket_mode = bool(payload.get("bracket_mode", false))
		if payload.has("stage"):
			bracket_stage = String(payload.get("stage", bracket_stage))
		if typeof(payload.get("dual_awards")) == TYPE_DICTIONARY:
			dual_awards = payload["dual_awards"]
		tournament_state_changed.emit(state, remaining_seconds)
		if state == "ENDING" and typeof(payload.get("results")) == TYPE_ARRAY:
			last_results = payload["results"]
			if typeof(payload.get("categories")) == TYPE_DICTIONARY:
				last_categories = payload["categories"]
			if InventoryController != null and not AuthenticationManager.access_token.is_empty():
				InventoryController.fetch_inventory()
			tournament_ended.emit(last_results, last_categories)
