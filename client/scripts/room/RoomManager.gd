extends Node
## Coordinates online multiplayer pond rooms, matchmaking, station occupancy, and strict separation from offline practice mode.
## Never spawns fake players or simulated bot competitors in online rooms.

enum GameMode {
	NONE,
	SINGLEPLAYER_PRACTICE,
	ONLINE_MULTIPLAYER,
}

signal room_list_updated(rooms: Array, ponds: Dictionary)
signal pond_rules_updated(active_rules: Dictionary, all_presets: Dictionary)
signal room_created(room_summary: Dictionary)
signal room_joined(room_info: Dictionary)
signal room_left(reason: String)
signal room_snapshot_applied(room_summary: Dictionary, player_count: int)
signal remote_player_spawned(player_id: String, snapshot: Dictionary)
signal remote_player_removed(player_id: String, reason: String)
signal station_occupancy_changed(stations: Dictionary)
signal lapak_lottery_drawn(station_id: int)
signal pond_atmosphere_updated(conditions: Dictionary, surface_clues: Array, aroma_saturation: float)
signal pond_records_updated(records: Array)
signal room_status_message(text: String)

var current_mode: GameMode = GameMode.NONE
var current_room_id: String = ""
var current_pond_id: String = "pond_jakarta_lele"
var current_room_type: String = "public"
var current_invite_code: String = ""
var local_station_id: int = 0
var station_owners: Dictionary = {} # int(station_id) -> String(player_id)
var room_summary: Dictionary = {}
var all_pond_rules: Dictionary = {}
var active_pond_rules: Dictionary = {}
var pond_conditions: Dictionary = {
	"weather": "clear",
	"weather_label": "Cerah Terik",
	"time_of_day": "day",
	"time_label": "Siang Galatama",
	"temperature_c": 30.2,
	"wind_speed_mps": 1.8,
	"wind_dir_x": 0.85,
	"wind_dir_z": 0.35,
	"turbidity": 0.36,
}
var pond_surface_clues: Array = []
var pond_records: Array = []
var room_aroma_saturation: float = 0.0
var total_online_players: int = 0
var busiest_room: Dictionary = {}
var scheduled_event: Dictionary = {}

var _http_list: HTTPRequest
var _http_create: HTTPRequest
var _http_records: HTTPRequest
var _arena_node: Node3D = null
var _local_player: Node3D = null
var _remote_players: Dictionary = {} # player_id -> RemotePlayerController
var _active_fight_fish_family: String = "catfish"

const LocalPlayerScene := preload("res://scenes/player/LocalPlayer.tscn")
const RemotePlayerScene := preload("res://scenes/player/RemotePlayer.tscn")


func _ready() -> void:
	_http_list = HTTPRequest.new()
	_http_create = HTTPRequest.new()
	_http_records = HTTPRequest.new()
	add_child(_http_list)
	add_child(_http_create)
	add_child(_http_records)
	_http_list.request_completed.connect(_on_rooms_listed)
	_http_create.request_completed.connect(_on_room_created)
	_http_records.request_completed.connect(_on_records_fetched)

	NetworkManager.socket_authenticated.connect(_on_socket_authenticated)
	NetworkManager.message_received.connect(_on_ws_message)
	NetworkManager.socket_disconnected.connect(_on_socket_disconnected)


func bind_pond_arena(arena: Node3D) -> void:
	_arena_node = arena


signal practice_started


func start_singleplayer_practice() -> void:
	if current_mode == GameMode.ONLINE_MULTIPLAYER:
		leave_online_room()
	_clear_entities()
	current_mode = GameMode.SINGLEPLAYER_PRACTICE
	current_room_id = "offline_practice"
	current_room_type = "offline_practice"
	if current_pond_id.is_empty():
		current_pond_id = "pond_jakarta_lele"
	if InventoryController != null and InventoryController.auto_apply_pond_preset and InventoryController.has_pond_loadout_preset(current_pond_id):
		InventoryController.apply_pond_loadout_preset(current_pond_id, true)
	practice_started.emit()
	active_pond_rules = get_offline_pond_rules(current_pond_id)
	pond_rules_updated.emit(active_pond_rules, all_pond_rules)
	local_station_id = 0
	station_owners.clear()
	var prac_name := LocalizationManager.t("practice_angler_name") if LocalizationManager != null else "Pemancing (Latihan Offline)"
	_spawn_local_player(Vector3(0.0, 0.0, -15.5), 0.0, prac_name)
	request_sit_station(13)
	room_status_message.emit(LocalizationManager.t("ctrl_practice_ready") if LocalizationManager != null else "Latihan • Racik umpan sesuai aturan kolam untuk mulai memancing")


static func get_offline_pond_rules(pond_id: String) -> Dictionary:
	var presets := {
		"pond_jakarta_lele": {
			"pond_id": "pond_jakarta_lele",
			"venue_name": "Kolam Utama Galatama Lele Jakarta",
			"rig_technique": "Pelampung / Glosor",
			"max_hooks_per_rig": 1,
			"max_line_tension_kg": 16.0,
			"babon_threshold_kg": 5.5,
			"jackpot_threshold_kg": 8.2,
			"jackpot_bonus_gold": 350,
			"allow_chumming_boman": true,
			"max_chum_per_session": 3,
			"prohibited_ingredients": ["ing_kroto_kristal"],
			"weighing_procedure": "Timbangan Digital Panitia & Cek Posisi Kail",
			"summary_bullets": [
				"Wajib 1 joran aktif & 1 kail tunggal barbless (tanpa kait balik).",
				"Kroto dilarang keras di Kolam Utama Galatama Lele Jakarta.",
				"WAJIB SAH KAIL DI MULUT — Foul-hook (badan/ekor/sirip/insang) diskualifikasi (0 poin).",
				"Wajib Catch & Release (lepaskan ikan hidup-hidup setelah ditimbang).",
			],
		},
		"pond_subang": {
			"pond_id": "pond_subang",
			"venue_name": "Kolam Galatama Subang Jaya",
			"rig_technique": "Pelampung Halus",
			"max_hooks_per_rig": 2,
			"max_line_tension_kg": 14.0,
			"babon_threshold_kg": 4.5,
			"jackpot_threshold_kg": 6.8,
			"jackpot_bonus_gold": 300,
			"allow_chumming_boman": true,
			"max_chum_per_session": 5,
			"prohibited_ingredients": [],
			"weighing_procedure": "Timbangan Digital Panitia & Cek Posisi Kail",
			"summary_bullets": [
				"Maksimal 2 mata kail barbless per rangkaian.",
				"Hanya ikan yang terkait sah di mulut yang masuk klasemen.",
				"Wajib Catch & Release setelah penimbangan.",
			],
		},
	}
	if presets.has(pond_id):
		return presets[pond_id]
	var fallback: Dictionary = presets["pond_jakarta_lele"].duplicate(true)
	fallback["pond_id"] = pond_id
	fallback["venue_name"] = {
		"pond_bogor_vip": "Telaga Babon Bogor VIP",
		"pond_cikole": "Pemancingan Cikole Asri",
		"pond_bekasi": "Arena Master Monster Bekasi",
	}.get(pond_id, pond_id)
	fallback["prohibited_ingredients"] = []
	if pond_id == "pond_bogor_vip":
		fallback["allow_chumming_boman"] = false
		fallback["max_chum_per_session"] = 0
	elif pond_id == "pond_bekasi":
		fallback["allow_chumming_boman"] = true
		fallback["max_chum_per_session"] = 2
	else:
		fallback["allow_chumming_boman"] = true
		fallback["max_chum_per_session"] = 5
	return fallback


func fetch_public_rooms(pond_id: String = "", room_type: String = "") -> void:
	if _http_list.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var query: PackedStringArray = []
	if not pond_id.is_empty():
		query.append("pond_id=" + pond_id.uri_encode())
	if not room_type.is_empty():
		query.append("room_type=" + room_type.uri_encode())
	var url := NetworkManager.http_base_url + "/api/v1/rooms"
	if not query.is_empty():
		url += "?" + "&".join(query)
	_http_list.request(url)


func create_room_rest(pond_id: String, room_type: String, password: String = "", max_players: int = 50) -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	if _http_create.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + AuthenticationManager.access_token,
	])
	var body := {
		"pond_id": pond_id,
		"room_type": room_type,
		"password": password,
		"max_players": clampi(max_players, 2, 50),
	}
	_http_create.request(
		NetworkManager.http_base_url + "/api/v1/rooms",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)


func join_quickplay(pond_id: String = "pond_subang", room_type: String = "public", event_id: String = "") -> void:
	if not NetworkManager.is_socket_authenticated():
		room_status_message.emit(LocalizationManager.t("ctrl_wait_ws_auth") if LocalizationManager != null else "Menunggu autentikasi WebSocket...")
		return
	var payload := {
		"mode": "quickplay",
		"pond_id": pond_id,
		"room_type": room_type,
	}
	if not event_id.strip_edges().is_empty():
		payload["event_id"] = event_id.strip_edges()
	NetworkManager.send_message("JOIN_ROOM", payload)


func join_busiest_room(fallback_pond_id: String = "pond_jakarta_lele") -> void:
	if not NetworkManager.is_socket_authenticated():
		room_status_message.emit(LocalizationManager.t("ctrl_wait_ws_auth") if LocalizationManager != null else "Menunggu autentikasi WebSocket...")
		return
	NetworkManager.send_message("JOIN_ROOM", {
		"mode": "busiest",
		"pond_id": fallback_pond_id,
		"room_type": "public",
	})


func join_direct_room(room_id: String, password: String = "", resume_token: String = "") -> void:
	if not NetworkManager.is_socket_authenticated():
		return
	NetworkManager.send_message("JOIN_ROOM", {
		"mode": "direct",
		"room_id": room_id,
		"password": password,
		"resume_token": resume_token,
	})


func join_by_invite_code(invite_code: String, password: String = "") -> void:
	if not NetworkManager.is_socket_authenticated():
		return
	NetworkManager.send_message("JOIN_ROOM", {
		"mode": "code",
		"invite_code": invite_code.strip_edges().to_upper(),
		"password": password,
	})


func leave_online_room() -> void:
	if current_mode == GameMode.ONLINE_MULTIPLAYER and NetworkManager.is_socket_authenticated():
		NetworkManager.send_message("LEAVE_ROOM", {})
	NetworkManager.set_resume_token("")
	_clear_entities()
	current_mode = GameMode.NONE
	current_room_id = ""
	current_invite_code = ""
	local_station_id = 0
	station_owners.clear()
	room_left.emit("left")


func request_sit_station(station_id: int) -> void:
	if current_mode == GameMode.SINGLEPLAYER_PRACTICE:
		_apply_offline_station(station_id, true)
		return
	if current_mode != GameMode.ONLINE_MULTIPLAYER:
		return
	if _local_player != null:
		_local_player._suppress_move_until_msec = Time.get_ticks_msec() + 900
	NetworkManager.send_message("STATION_ACTION", {
		"action": "sit",
		"station_id": station_id,
	})


func request_stand_station() -> void:
	if current_mode == GameMode.SINGLEPLAYER_PRACTICE:
		_apply_offline_station(0, false)
		return
	if current_mode != GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("STATION_ACTION", {
		"action": "stand",
		"station_id": 0,
	})


func fetch_pond_records() -> void:
	if _http_records == null or _http_records.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_records.request(NetworkManager.http_base_url + "/api/v1/records")


func request_draw_lapak() -> void:
	AudioManager.play_lapak_draw()
	if current_mode == GameMode.SINGLEPLAYER_PRACTICE:
		var drawn := 1 + (randi() % 50)
		_apply_offline_station(drawn, true)
		lapak_lottery_drawn.emit(drawn)
		return
	if current_mode == GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("STATION_ACTION", {
			"action": "draw",
			"station_id": 0,
		})


func request_set_time_of_day(mode: String = "") -> void:
	var next_tod := mode
	if next_tod.is_empty():
		var cur := String(pond_conditions.get("time_of_day", "day"))
		next_tod = "dusk" if cur == "day" else ("night" if cur == "dusk" else "day")
	if current_mode == GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("STATION_ACTION", {
			"action": "set_time",
			"time_of_day": next_tod,
		})
	else:
		pond_conditions["time_of_day"] = next_tod
		pond_conditions["time_label"] = "Malam Galatama (Starlight)" if next_tod == "night" else ("Sore Senja" if next_tod == "dusk" else "Siang Galatama")
		pond_conditions["temperature_c"] = 24.5 if next_tod == "night" else (27.2 if next_tod == "dusk" else 30.2)
		_push_atmosphere_to_arena()
		pond_atmosphere_updated.emit(pond_conditions, pond_surface_clues, room_aroma_saturation)


func sync_starlight_for_time_of_day(enabled: bool) -> void:
	if _local_player != null and _local_player.get("_fishing_rig") != null:
		_local_player._fishing_rig.set_starlight_active(enabled)
	for pid in _remote_players.keys():
		var rp = _remote_players[pid]
		if rp != null and rp.get("_fishing_rig") != null:
			rp._fishing_rig.set_starlight_active(enabled)


func set_remote_nameplates_visible(vis: bool) -> void:
	for pid in _remote_players.keys():
		var rp = _remote_players[pid]
		if rp != null and rp.get("_name_label") != null:
			rp._name_label.visible = vis


func find_nearest_free_station(world_pos: Vector3, max_dist: float = 4.2) -> int:
	var best_id := 0
	var best_d := max_dist
	for st_id in range(1, 51):
		if station_owners.has(st_id) and String(station_owners[st_id]) != AuthenticationManager.player_id:
			continue
		var st_pos := get_station_world_position(st_id)
		var d := Vector2(world_pos.x, world_pos.z).distance_to(Vector2(st_pos.x, st_pos.z))
		if d < best_d:
			best_d = d
			best_id = st_id
	return best_id


static func get_station_world_position(station_id: int) -> Vector3:
	if station_id < 1 or station_id > 50:
		return Vector3.ZERO
	var spacing := 2.2
	if station_id <= 25:
		return Vector3(-26.4 + float(station_id - 1) * spacing, 0.0, -13.4)
	return Vector3(26.4 - float(station_id - 26) * spacing, 0.0, 13.4)


static func get_station_yaw(station_id: int) -> float:
	return 0.0 if station_id <= 25 else PI


func _on_socket_authenticated(payload: Dictionary) -> void:
	var resumable := String(payload.get("resumable_room_id", ""))
	var saved_resume := NetworkManager.get_resume_token()
	if not resumable.is_empty() and not saved_resume.is_empty():
		room_status_message.emit(LocalizationManager.t("ctrl_resuming_room", [resumable]) if LocalizationManager != null else ("Memulihkan sesi kolam aktif (%s)..." % resumable))
		join_direct_room(resumable, "", saved_resume)
	elif current_mode == GameMode.ONLINE_MULTIPLAYER and not current_room_id.is_empty():
		# Server confirmed there is no active room to resume after reconnect; clear stale local room cleanly.
		leave_online_room()


func _on_socket_disconnected(reason: String) -> void:
	if current_mode == GameMode.ONLINE_MULTIPLAYER:
		room_status_message.emit(LocalizationManager.t("ctrl_reconnecting", [reason]) if LocalizationManager != null else ("Koneksi terputus (%s) — mencoba reconnect otomatis..." % reason))


func _on_ws_message(msg_type: String, payload: Dictionary, _envelope: Dictionary) -> void:
	match msg_type:
		"ROOM_JOINED":
			_handle_room_joined(payload)
		"ROOM_SNAPSHOT":
			_handle_room_snapshot(payload)
		"PLAYER_JOINED":
			_handle_player_joined(payload)
		"PLAYER_LEFT":
			_handle_player_left(payload)
		"PLAYER_MOVED":
			_handle_players_moved(payload)
		"STATION_UPDATED":
			_handle_station_updated(payload)
		"PLAYER_EMOTED":
			_handle_player_emoted(payload)
		"BAIT_ATTACHED":
			var angler := String(payload.get("player_id", ""))
			if _remote_players.has(angler):
				_remote_players[angler].show_bait_change()
		"CHUM_ACCEPTED":
			var chum_pid := String(payload.get("player_id", ""))
			var chum_pos := Vector3(float(payload.get("x", 0.0)), 0.0, float(payload.get("z", 0.0)))
			AudioManager.play_chum_splash(chum_pid != AuthenticationManager.player_id)
			if _arena_node != null and _arena_node.has_method("register_water_splash"):
				_arena_node.register_water_splash(chum_pos, 1.32)
		"CAST_ACCEPTED":
			_handle_cast_accepted(payload)
		"BITE_EVENT":
			if _local_player != null and String(payload.get("player_id", "")) == AuthenticationManager.player_id:
				_local_player.on_bite_detected()
		"HOOK_RESULT":
			_handle_hook_result(payload)
		"FIGHT_STATE":
			if _local_player != null:
				var dist_m := float(payload.get("distance_m", 12.0))
				_local_player.on_fight_state(
					dist_m,
					float(payload.get("tension", 0.3)),
					float(payload.get("rod_angle", 48.0)),
					_local_player.reeling,
					bool(payload.get("can_land", false)),
					float(payload.get("line_out_speed_mps", payload.get("line_out_speed", 0.0))),
					float(payload.get("fish_pull_axis", 0.0)),
					float(payload.get("headshake_pulse", 0.0))
				)
				if _arena_node != null and _arena_node.get("fish_visuals") != null:
					_arena_node.fish_visuals.update_active_fight_fish(
						_local_player.get_bobber_world_position(),
						_local_player.global_position,
						String(payload.get("size_tier", "medium")),
						String(payload.get("hook_location", "mouth")),
						dist_m,
						_active_fight_fish_family,
						bool(payload.get("has_jackpot_ribbon", false)),
						String(payload.get("phase", "")),
						float(payload.get("headshake_pulse", 0.0))
					)
		"FIGHT_EVENT":
			_handle_fight_event(payload)
		"POND_ATMOSPHERE":
			_handle_pond_atmosphere(payload)
		"LANDING_RESULT":
			_handle_landing_result(payload)
		"CHUM_ACCEPTED":
			var c_pid := String(payload.get("player_id", ""))
			var is_remote_chum := (c_pid != AuthenticationManager.player_id)
			var cpos := Vector3(float(payload.get("x", 0.0)), 0.0, float(payload.get("z", 0.0)))
			AudioManager.play_chum_splash(is_remote_chum)
			if _arena_node != null and _arena_node.has_method("register_water_splash"):
				_arena_node.register_water_splash(cpos, 1.35)


func _handle_room_joined(payload: Dictionary) -> void:
	if current_mode == GameMode.SINGLEPLAYER_PRACTICE:
		_clear_entities()
	current_mode = GameMode.ONLINE_MULTIPLAYER
	current_room_id = String(payload.get("room_id", ""))
	current_pond_id = String(payload.get("pond_id", "pond_subang"))
	current_room_type = String(payload.get("room_type", "public"))
	current_invite_code = String(payload.get("invite_code", ""))
	local_station_id = int(payload.get("station_id", 0))

	var resume_tok := String(payload.get("resume_token", ""))
	if not resume_tok.is_empty():
		NetworkManager.set_resume_token(resume_tok, current_room_id)
	if typeof(payload.get("currencies")) == TYPE_DICTIONARY and not (payload["currencies"] as Dictionary).is_empty():
		EconomyController.apply_server_balances(payload["currencies"])

	var spawn: Dictionary = payload.get("spawn", {})
	var spawn_pos := Vector3(
		float(spawn.get("x", 0.0)),
		float(spawn.get("y", 0.0)),
		float(spawn.get("z", -15.5))
	)
	var spawn_yaw := float(spawn.get("yaw", 0.0))
	_spawn_local_player(spawn_pos, spawn_yaw, AuthenticationManager.display_name)
	if _local_player != null:
		_local_player.apply_station_state(local_station_id, spawn_pos, spawn_yaw)
	if InventoryController != null and InventoryController.auto_apply_pond_preset and InventoryController.has_pond_loadout_preset(current_pond_id):
		InventoryController.apply_pond_loadout_preset(current_pond_id, true)
	if AnalyticsManager != null:
		var ev_name := "duel_joined" if current_room_type == "duel_1v1" else "room_joined"
		AnalyticsManager.track_event(ev_name, {"pond_id": current_pond_id, "room_type": current_room_type})

	room_joined.emit(payload)


func _handle_room_snapshot(payload: Dictionary) -> void:
	room_summary = payload.get("room", {})
	if typeof(payload.get("rules")) == TYPE_DICTIONARY:
		active_pond_rules = payload["rules"]
		pond_rules_updated.emit(active_pond_rules, all_pond_rules)
	if typeof(payload.get("pond_records")) == TYPE_ARRAY:
		pond_records = payload["pond_records"]
		pond_records_updated.emit(pond_records)
	if typeof(payload.get("conditions")) == TYPE_DICTIONARY:
		pond_conditions = payload["conditions"]
		if typeof(payload.get("surface_clues")) == TYPE_ARRAY:
			pond_surface_clues = payload["surface_clues"]
		room_aroma_saturation = float(payload.get("aroma_saturation", room_aroma_saturation))
		_push_atmosphere_to_arena()
		pond_atmosphere_updated.emit(pond_conditions, pond_surface_clues, room_aroma_saturation)
	station_owners.clear()
	var raw_stations: Dictionary = payload.get("stations", {})
	for k in raw_stations.keys():
		station_owners[int(String(k))] = String(raw_stations[k])

	var seen_remote_ids: Dictionary = {}
	var players_arr: Array = payload.get("players", [])
	for item in players_arr:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var snap: Dictionary = item
		var pid := String(snap.get("player_id", ""))
		if pid.is_empty():
			continue
		if pid == AuthenticationManager.player_id:
			local_station_id = int(snap.get("station_id", 0))
			var pos := Vector3(float(snap.get("x", 0.0)), float(snap.get("y", 0.0)), float(snap.get("z", -15.5)))
			var yaw := float(snap.get("yaw", 0.0))
			_spawn_local_player(pos, yaw, String(snap.get("display_name", AuthenticationManager.display_name)))
			_local_player.apply_station_state(local_station_id, pos, yaw)
			_local_player.apply_cosmetics_and_bobber_from_snapshot(snap)
		else:
			seen_remote_ids[pid] = true
			_upsert_remote_player(snap)

	# Prune stale remote entities no longer in authoritative room snapshot
	for existing_id in _remote_players.keys():
		if not seen_remote_ids.has(existing_id):
			var node: Node = _remote_players[existing_id]
			node.queue_free()
			_remote_players.erase(existing_id)

	station_occupancy_changed.emit(station_owners)
	room_snapshot_applied.emit(room_summary, players_arr.size())


func _handle_pond_atmosphere(payload: Dictionary) -> void:
	if typeof(payload.get("pond_records")) == TYPE_ARRAY:
		pond_records = payload["pond_records"]
		pond_records_updated.emit(pond_records)
	if typeof(payload.get("conditions")) == TYPE_DICTIONARY:
		pond_conditions = payload["conditions"]
	if typeof(payload.get("surface_clues")) == TYPE_ARRAY:
		pond_surface_clues = payload["surface_clues"]
	room_aroma_saturation = float(payload.get("aroma_saturation", room_aroma_saturation))
	_push_atmosphere_to_arena()
	pond_atmosphere_updated.emit(pond_conditions, pond_surface_clues, room_aroma_saturation)


func _push_atmosphere_to_arena() -> void:
	if _arena_node == null:
		return
	if _arena_node.has_method("update_pond_wind"):
		_arena_node.update_pond_wind(
			Vector2(float(pond_conditions.get("wind_dir_x", 0.85)), float(pond_conditions.get("wind_dir_z", 0.35))),
			float(pond_conditions.get("wind_speed_mps", 1.8)),
			float(pond_conditions.get("turbidity", 0.36))
		)
	if _arena_node.has_method("apply_pond_atmosphere"):
		_arena_node.apply_pond_atmosphere(pond_conditions, pond_surface_clues)


func _handle_player_joined(payload: Dictionary) -> void:
	var snap: Dictionary = payload.get("player", {})
	var pid := String(snap.get("player_id", ""))
	if pid.is_empty():
		return
	if pid == AuthenticationManager.player_id:
		if _local_player != null:
			_local_player.apply_cosmetics_and_bobber_from_snapshot(snap)
		return
	var st := int(snap.get("station_id", 0))
	if st > 0:
		station_owners[st] = pid
		station_occupancy_changed.emit(station_owners)
	_upsert_remote_player(snap)
	remote_player_spawned.emit(pid, snap)


func _handle_cast_accepted(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var bpos := Vector3(float(payload.get("bobber_x", 0.0)), 0.0, float(payload.get("bobber_z", 0.0)))
	var dist_m := float(payload.get("distance_m", 0.0))
	var flight_ms := int(payload.get("flight_ms", 650))
	if bool(payload.get("reconnected", false)):
		flight_ms = 0
	var rig_t := String(payload.get("rig_type", "float"))
	if pid == AuthenticationManager.player_id and _local_player != null:
		_local_player.set_cast_stance(bool(payload.get("standing_cast", _local_player.is_standing_cast())))
		_local_player.on_cast_accepted(bpos, flight_ms, dist_m, rig_t)
	elif _remote_players.has(pid):
		_remote_players[pid].on_remote_cast(bpos, flight_ms, bool(payload.get("standing_cast", false)), rig_t)


func _handle_hook_result(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var hooked := bool(payload.get("hooked", false))
	if pid == AuthenticationManager.player_id:
		if hooked:
			var sp_id := String(payload.get("species_id", ""))
			var fam := String(payload.get("fish_family", ""))
			if not sp_id.is_empty():
				_active_fight_fish_family = sp_id
			elif not fam.is_empty():
				_active_fight_fish_family = fam
			else:
				_active_fight_fish_family = "carp" if current_pond_id in ["pond_subang", "pond_cikole"] else "catfish"
		elif _local_player != null:
			_local_player.on_line_cleared("bite_missed")
	elif _remote_players.has(pid):
		_remote_players[pid].on_remote_fight_event("hooked" if hooked else "bite_missed")


func _handle_fight_event(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var ev := String(payload.get("event", ""))
	if pid == AuthenticationManager.player_id and _local_player != null:
		if ev in ["bite_missed", "line_snapped", "rod_snapped", "fish_escaped", "line_retrieved"]:
			_local_player.on_line_cleared(ev)
			if _arena_node != null and _arena_node.get("fish_visuals") != null:
				_arena_node.fish_visuals.hide_active_fight_fish()
	elif _remote_players.has(pid):
		_remote_players[pid].on_remote_fight_event(ev)


func _handle_landing_result(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var is_valid := bool(payload.get("is_valid_catch", true))
	if pid == AuthenticationManager.player_id and _local_player != null:
		_local_player.on_fish_landed(is_valid, String(payload.get("species_id", "lele_master")))
		if _arena_node != null and _arena_node.get("fish_visuals") != null:
			_arena_node.fish_visuals.show_landed_fish_inspection(_local_player.get_camera_3d(), payload)
	elif _remote_players.has(pid):
		_remote_players[pid].on_remote_fight_event("landed")


func _handle_player_left(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var reason := String(payload.get("reason", "left"))
	if pid.is_empty():
		return
	if reason == "disconnected":
		if _remote_players.has(pid):
			_remote_players[pid].set_connection_state(false)
		return

	for st_id in station_owners.keys():
		if String(station_owners[st_id]) == pid:
			station_owners.erase(st_id)
	station_occupancy_changed.emit(station_owners)

	if _remote_players.has(pid):
		_remote_players[pid].queue_free()
		_remote_players.erase(pid)
	remote_player_removed.emit(pid, reason)


func _handle_players_moved(payload: Dictionary) -> void:
	var list: Array = payload.get("players", [])
	for item in list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var delta_info: Dictionary = item
		var pid := String(delta_info.get("player_id", ""))
		if pid == AuthenticationManager.player_id:
			if _local_player != null:
				_local_player.reconcile_from_server(delta_info)
		elif _remote_players.has(pid):
			_remote_players[pid].push_network_snapshot(delta_info)


func _handle_station_updated(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var st_id := int(payload.get("station_id", 0))
	var prev_id := int(payload.get("prev_id", 0))
	var pos := Vector3(float(payload.get("x", 0.0)), float(payload.get("y", 0.0)), float(payload.get("z", 0.0)))
	var yaw := float(payload.get("yaw", 0.0))

	if prev_id > 0 and station_owners.get(prev_id, "") == pid:
		station_owners.erase(prev_id)
	for k in station_owners.keys():
		if station_owners[k] == pid and int(k) != st_id:
			station_owners.erase(k)
	if st_id > 0:
		station_owners[st_id] = pid

	if pid == AuthenticationManager.player_id:
		local_station_id = st_id
		if _local_player != null:
			_local_player.apply_station_state(st_id, pos, yaw)
		if bool(payload.get("drawn_randomly", false)) and st_id > 0:
			lapak_lottery_drawn.emit(st_id)
	elif _remote_players.has(pid):
		_remote_players[pid].apply_station_update(st_id, pos, yaw)

	station_occupancy_changed.emit(station_owners)


func _handle_player_emoted(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	var emote_id := String(payload.get("emote_id", ""))
	if pid == AuthenticationManager.player_id and _local_player != null:
		_local_player.show_emote_bubble(emote_id)
	elif _remote_players.has(pid):
		_remote_players[pid].show_emote_bubble(emote_id)


func _spawn_local_player(pos: Vector3, yaw: float, disp_name: String) -> void:
	if _arena_node == null:
		return
	if _local_player == null:
		_local_player = LocalPlayerScene.instantiate()
		_arena_node.add_child(_local_player)
	_local_player.setup_local(disp_name, pos, yaw)


func _upsert_remote_player(snap: Dictionary) -> void:
	if _arena_node == null:
		return
	var pid := String(snap.get("player_id", ""))
	var remote: Node3D
	if _remote_players.has(pid):
		remote = _remote_players[pid]
	else:
		remote = RemotePlayerScene.instantiate()
		_arena_node.add_child(remote)
		_remote_players[pid] = remote
	remote.apply_initial_snapshot(snap)


func _apply_offline_station(station_id: int, sitting: bool) -> void:
	if _local_player == null:
		return
	if sitting and station_id >= 1 and station_id <= 50:
		local_station_id = station_id
		station_owners = {station_id: "offline_local"}
		_local_player.apply_station_state(station_id, get_station_world_position(station_id), get_station_yaw(station_id))
	else:
		local_station_id = 0
		station_owners.clear()
		var p := _local_player.global_position
		p.z = -14.8 if p.z < 0.0 else 14.8
		_local_player.apply_station_state(0, p, _local_player.rotation.y)
	station_occupancy_changed.emit(station_owners)


func _clear_entities() -> void:
	if _local_player != null:
		_local_player.queue_free()
		_local_player = null
	for pid in _remote_players.keys():
		_remote_players[pid].queue_free()
	_remote_players.clear()


func _on_rooms_listed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		total_online_players = int(d.get("total_online_players", 0))
		if typeof(d.get("busiest_room")) == TYPE_DICTIONARY:
			busiest_room = d["busiest_room"]
		else:
			busiest_room = {}
		if typeof(d.get("scheduled_event")) == TYPE_DICTIONARY:
			scheduled_event = d["scheduled_event"]
		else:
			scheduled_event = {}
		if typeof(d.get("pond_rules")) == TYPE_DICTIONARY:
			all_pond_rules = d["pond_rules"]
			if all_pond_rules.has(current_pond_id):
				active_pond_rules = all_pond_rules[current_pond_id]
			pond_rules_updated.emit(active_pond_rules, all_pond_rules)
		room_list_updated.emit(d.get("rooms", []), d.get("ponds", {}))


func _on_room_created(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	if code == 201 and typeof(d.get("room")) == TYPE_DICTIONARY:
		room_created.emit(d["room"])


func _on_records_fetched(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		if typeof(d.get("records")) == TYPE_ARRAY:
			pond_records = d["records"]
			pond_records_updated.emit(pond_records)
