extends Node
## Manages Guest authentication, Google Sign-In, Guest-to-Google account linking, and JWT session refresh.
## Supports `--profile=<slot>` CLI argument so multiple real clients can run simultaneously on one dev workstation.

signal auth_succeeded(profile: Dictionary)
signal auth_failed(error_message: String)
signal account_linked(profile: Dictionary)
signal profile_updated(profile: Dictionary)
signal account_deleted()
signal guest_prepared(id: String)

var access_token: String = ""
var refresh_token: String = ""
var player_id: String = ""
var display_name: String = ""
var user_data: Dictionary = {}
var profile_data: Dictionary = {}
var profile_slot: String = "default"

var _http: HTTPRequest
var _pending_action: String = ""
var _last_guest_name: String = ""
var _guest_retry_count: int = 0
var _guest_recreate_attempted: bool = false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			profile_slot = arg.trim_prefix("--profile=").strip_edges()

	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)


func _save_path() -> String:
	return "user://galatama_auth_%s.cfg" % profile_slot


func _cfg_pass() -> String:
	var uid := OS.get_unique_id()
	if uid.is_empty():
		uid = "galatama_local_device"
	return ("galatama_v1_cred_key_" + uid + "_" + profile_slot).sha256_text()


func _load_auth_cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	if not has_account_file():
		return cfg
	# Select the legacy text reader before attempting to decrypt.
	var file := FileAccess.open(_save_path(), FileAccess.READ)
	if file != null and file.get_32() == 0x43454447:
		cfg.load_encrypted_pass(_save_path(), _cfg_pass())
	else:
		cfg.load(_save_path())
	return cfg


func _save_auth_cfg(cfg: ConfigFile) -> bool:
	return cfg.save_encrypted_pass(_save_path(), _cfg_pass()) == OK


func has_account_file() -> bool:
	return FileAccess.file_exists(_save_path())


func saved_player_id() -> String:
	return String(_load_auth_cfg().get_value("auth", "player_id", ""))


func prepare_guest(preferred_name: String) -> void:
	# Prepare credentials in the background without opening a multiplayer socket
	# or replacing a returning player's saved login.
	if has_account_file() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "guest_setup"
	_http.timeout = 4.0
	var err := _http.request(NetworkManager.http_base_url + "/api/v1/auth/guest",
			PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST,
			JSON.stringify({"display_name": preferred_name}))
	if err != OK:
		_finish_guest_setup({})


func _finish_guest_setup(data: Dictionary) -> void:
	_pending_action = ""
	_http.timeout = 10.0
	var id := String(data.get("user", {}).get("id", ""))
	var dev := String(data.get("guest_device_id", ""))
	var secret := String(data.get("guest_secret", ""))
	if id.is_empty() or dev.is_empty() or secret.is_empty() or has_saved_guest_credentials():
		guest_prepared.emit(saved_player_id())
		return
	var cfg := _load_auth_cfg()
	cfg.set_value("auth", "guest_device_id", dev)
	cfg.set_value("auth", "guest_secret", secret)
	cfg.set_value("auth", "player_id", id)
	cfg.set_value("auth", "display_name", String(data.get("profile", {}).get("display_name", "")))
	guest_prepared.emit(id if _save_auth_cfg(cfg) else "")


func has_saved_guest_credentials() -> bool:
	var cfg := _load_auth_cfg()
	return not String(cfg.get_value("auth", "guest_device_id", "")).is_empty()


func get_saved_display_name() -> String:
	var cfg := _load_auth_cfg()
	return String(cfg.get_value("auth", "display_name", ""))


func login_as_guest(preferred_name: String = "") -> void:
	if _pending_action == "guest_setup":
		await guest_prepared
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return

	var cfg := _load_auth_cfg()
	var dev_id := String(cfg.get_value("auth", "guest_device_id", ""))
	var secret := String(cfg.get_value("auth", "guest_secret", ""))

	_last_guest_name = preferred_name.strip_edges()
	var body := {
		"display_name": _last_guest_name,
		"guest_device_id": dev_id,
		"guest_secret": secret,
	}
	_pending_action = "guest_login"
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := _http.request(
		NetworkManager.http_base_url + "/api/v1/auth/guest",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)
	if err != OK:
		auth_failed.emit(LocalizationManager.t("auth_err_connect_fmt", [err]) if LocalizationManager != null else ("Gagal menghubungi server auth (%d)" % err))


func login_with_google(google_id_token: String, preferred_name: String = "") -> void:
	if _pending_action == "guest_setup":
		await guest_prepared
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "google_login"
	var headers := PackedStringArray(["Content-Type: application/json"])
	var body := {
		"id_token": google_id_token,
		"display_name": preferred_name,
	}
	_http.request(
		NetworkManager.http_base_url + "/api/v1/auth/google",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)


func link_guest_to_google(google_id_token: String) -> void:
	if access_token.is_empty() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "link_google"
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + access_token,
	])
	_http.request(
		NetworkManager.http_base_url + "/api/v1/auth/link/google",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify({"id_token": google_id_token})
	)


func update_profile_display(new_name: String, avatar_id: String = "") -> void:
	if access_token.is_empty() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "update_profile"
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + access_token,
	])
	var body := {"display_name": new_name.strip_edges()}
	if not avatar_id.is_empty():
		body["avatar_id"] = avatar_id
	_http.request(
		NetworkManager.http_base_url + "/api/v1/me/profile",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)


func update_character_appearance(cfg: Dictionary) -> void:
	if access_token.is_empty():
		return
	var req := HTTPRequest.new()
	add_child(req)
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + access_token,
	])
	var body := {
		"gender": String(cfg.get("gender", "male")),
		"hairstyle": String(cfg.get("hairstyle", "short")),
		"hair_color": String(cfg.get("hair_color", "jet_black")),
		"skin_tone": String(cfg.get("skin_tone", "sawo_matang")),
		"wear_cap": bool(cfg.get("wear_cap", true)),
	}
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, raw: PackedByteArray):
		req.queue_free()
		if code >= 200 and code < 300:
			var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("profile")) == TYPE_DICTIONARY:
				profile_data = parsed["profile"]
				profile_updated.emit(profile_data)
	)
	req.request(
		NetworkManager.http_base_url + "/api/v1/profile/appearance",
		headers,
		HTTPClient.METHOD_PUT,
		JSON.stringify(body)
	)


func refresh_session() -> void:
	if refresh_token.is_empty() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "refresh"
	var headers := PackedStringArray(["Content-Type: application/json"])
	_http.request(
		NetworkManager.http_base_url + "/api/v1/auth/refresh",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify({"refresh_token": refresh_token})
	)


func delete_my_account() -> void:
	if access_token.is_empty() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_action = "delete_account"
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + access_token,
	])
	_http.request(
		NetworkManager.http_base_url + "/api/v1/profile/me",
		headers,
		HTTPClient.METHOD_DELETE,
		""
	)


func clear_saved_credentials() -> void:
	var dir := DirAccess.open("user://")
	if dir != null and dir.file_exists(_save_path().trim_prefix("user://")):
		dir.remove(_save_path().trim_prefix("user://"))


func save_resume_session(resume_tok: String, room_id: String = "") -> void:
	var cfg := _load_auth_cfg()
	cfg.set_value("session", "resume_token", resume_tok)
	if not room_id.is_empty():
		cfg.set_value("session", "resumable_room_id", room_id)
	cfg.set_value("session", "saved_unix_sec", int(Time.get_unix_time_from_system()))
	_save_auth_cfg(cfg)


func load_valid_resume_token(max_age_sec: int = 65) -> String:
	var cfg := _load_auth_cfg()
	var tok := String(cfg.get_value("session", "resume_token", ""))
	if tok.is_empty():
		return ""
	var saved_ts := int(cfg.get_value("session", "saved_unix_sec", 0))
	var now_ts := int(Time.get_unix_time_from_system())
	if now_ts - saved_ts > max_age_sec:
		return ""
	return tok


func _on_http_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if response_code == 0 and _pending_action == "guest_login" and _guest_retry_count < 2:
		_guest_retry_count += 1
		get_tree().create_timer(0.45 * float(_guest_retry_count)).timeout.connect(func():
			login_as_guest(_last_guest_name)
		)
		return
	_guest_retry_count = 0
	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text) if not text.strip_edges().is_empty() else null
	var data: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if _pending_action == "guest_setup":
		_finish_guest_setup(data if response_code >= 200 and response_code < 300 else {})
		return

	if response_code == 401 and _pending_action == "guest_login" and has_saved_guest_credentials() and not _guest_recreate_attempted:
		# Saved guest credentials are no longer valid on this server (e.g. switched server or restarted local dev memory server).
		# Clear stale local guest file once and register a fresh guest cleanly instead of soft-locking login.
		_guest_recreate_attempted = true
		clear_saved_credentials()
		call_deferred("login_as_guest", _last_guest_name)
		return
	_guest_recreate_attempted = false

	if response_code < 200 or response_code >= 300:
		var err_obj: Dictionary = data.get("error", {}) if typeof(data.get("error", {})) == TYPE_DICTIONARY else {}
		var msg := String(err_obj.get("message", "HTTP %d" % response_code))
		auth_failed.emit(msg)
		return

	if _pending_action == "delete_account":
		NetworkManager.disconnect_cleanly()
		clear_saved_credentials()
		access_token = ""
		refresh_token = ""
		player_id = ""
		display_name = ""
		user_data = {}
		profile_data = {}
		account_deleted.emit()
		return

	if _pending_action == "update_profile":
		var p_new: Dictionary = data.get("profile", {})
		if not p_new.is_empty():
			profile_data = p_new
			display_name = String(profile_data.get("display_name", display_name))
			var cfg_u := _load_auth_cfg()
			cfg_u.set_value("auth", "display_name", display_name)
			_save_auth_cfg(cfg_u)
			profile_updated.emit(profile_data)
		return

	access_token = String(data.get("access_token", ""))
	refresh_token = String(data.get("refresh_token", ""))
	user_data = data.get("user", {})
	profile_data = data.get("profile", {})
	player_id = String(user_data.get("id", ""))
	display_name = String(profile_data.get("display_name", "Angler"))
	if profile_data.has("gender") and not String(profile_data.get("gender", "")).is_empty():
		var h_cls = load("res://scripts/player/HumanoidAnglerVisual.gd")
		if h_cls != null:
			h_cls.save_local_customization({
				"gender": String(profile_data.get("gender", "male")),
				"hairstyle": String(profile_data.get("hairstyle", "short")),
				"hair_color": String(profile_data.get("hair_color", "jet_black")),
				"skin_tone": String(profile_data.get("skin_tone", "sawo_matang")),
				"wear_cap": bool(profile_data.get("wear_cap", true)),
			})

	var currencies: Dictionary = data.get("currencies", {})
	if not currencies.is_empty():
		EconomyController.apply_server_balances(currencies)

	var cfg := _load_auth_cfg()
	var dev_id := String(data.get("guest_device_id", ""))
	var g_secret := String(data.get("guest_secret", ""))
	if not dev_id.is_empty():
		cfg.set_value("auth", "guest_device_id", dev_id)
	if not g_secret.is_empty():
		cfg.set_value("auth", "guest_secret", g_secret)
	cfg.set_value("auth", "refresh_token", refresh_token)
	cfg.set_value("auth", "player_id", player_id)
	cfg.set_value("auth", "display_name", display_name)
	_save_auth_cfg(cfg)

	if _pending_action == "link_google":
		account_linked.emit(profile_data)
	elif _pending_action == "refresh":
		auth_succeeded.emit(profile_data)
		if not NetworkManager.is_socket_authenticated():
			NetworkManager.connect_with_token(access_token, load_valid_resume_token(65))
	else:
		auth_succeeded.emit(profile_data)
		NetworkManager.connect_with_token(access_token, load_valid_resume_token(65))
