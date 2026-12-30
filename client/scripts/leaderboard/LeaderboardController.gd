extends Node
## Receives server-calculated LEADERBOARD_UPDATE snapshots and authentic Galatama categories
## (Induk C1/C2/C3, Total Wilayah A & Wilayah B, and Ikan Berpita Jackpot winners).

signal leaderboard_updated(ranking_mode: String, entries: Array)
signal categories_updated(categories: Dictionary)
signal global_leaderboard_updated(season: String, entries: Array)
signal my_catches_updated(catches: Array)

var ranking_mode: String = "heaviest_single"
var entries: Array = []
var categories: Dictionary = {}
var global_season: String = "Musim Nusantara 1"
var global_entries: Array = []
var my_catches: Array = []
var _http_global: HTTPRequest
var _http_catches: HTTPRequest


func _ready() -> void:
	_http_global = HTTPRequest.new()
	_http_catches = HTTPRequest.new()
	add_child(_http_global)
	add_child(_http_catches)
	_http_global.request_completed.connect(_on_global_loaded)
	_http_catches.request_completed.connect(_on_catches_loaded)
	NetworkManager.message_received.connect(_on_ws_message)


func fetch_global_leaderboard() -> void:
	if _http_global == null or _http_global.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_global.request(NetworkManager.http_base_url + "/api/v1/leaderboard/global")


func fetch_my_catches() -> void:
	if AuthenticationManager.access_token.is_empty() or _http_catches == null or _http_catches.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var hdrs := PackedStringArray(["Authorization: Bearer " + AuthenticationManager.access_token])
	_http_catches.request(NetworkManager.http_base_url + "/api/v1/catches", hdrs)


func _on_catches_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		my_catches = d.get("catches", []) if typeof(d.get("catches")) == TYPE_ARRAY else []
		my_catches_updated.emit(my_catches)


func _on_global_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		global_season = String(d.get("season", global_season))
		if typeof(d.get("entries")) == TYPE_ARRAY:
			global_entries = d["entries"]
		global_leaderboard_updated.emit(global_season, global_entries)


func reset_session() -> void:
	ranking_mode = "heaviest_single"
	entries.clear()
	categories.clear()
	categories_updated.emit(categories)
	leaderboard_updated.emit(ranking_mode, entries)


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "LEADERBOARD_UPDATE":
		ranking_mode = String(payload.get("mode", ranking_mode))
		entries = payload.get("entries", [])
		if typeof(payload.get("categories")) == TYPE_DICTIONARY:
			categories = payload["categories"]
			categories_updated.emit(categories)
		leaderboard_updated.emit(ranking_mode, entries)
	elif msg_type == "ROOM_SNAPSHOT":
		ranking_mode = String(payload.get("ranking_mode", "heaviest_single"))
		entries = payload.get("leaderboard", []) if typeof(payload.get("leaderboard")) == TYPE_ARRAY else []
		categories = payload.get("leaderboard_categories", {}) if typeof(payload.get("leaderboard_categories")) == TYPE_DICTIONARY else {}
		categories_updated.emit(categories)
		leaderboard_updated.emit(ranking_mode, entries)
