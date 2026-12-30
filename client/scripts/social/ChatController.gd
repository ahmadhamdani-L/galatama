extends Node
## Handles realtime room/whisper chat, chat moderation reporting, friends & blocks, live room invitations, and clans.

signal chat_message_received(sender_id: String, display_name: String, clan_tag: String, channel: String, text: String)
signal room_invitation_received(invite_payload: Dictionary)
signal friends_updated(friends: Array)
signal clans_updated(clans: Array)
signal bait_trades_updated(trades: Array)
signal clan_war_matches_updated(matches: Array)
signal social_feedback(message: String)

var friends_list: Array = []
var clans_list: Array = []
var bait_trades: Array = []
var clan_war_matches: Array = []

var _http_friends: HTTPRequest
var _http_clans: HTTPRequest
var _http_trades: HTTPRequest
var _http_cw_matches: HTTPRequest
var _http_action: HTTPRequest
var _social_queue: Array[Dictionary] = []
var _social_inflight: bool = false
var _terms_dialog: ConfirmationDialog
var _accepted_by := ""

const CHAT_POLICY := "2026-12-30"

func _may_send(send_after_accept: Callable) -> bool:
	var uid := AuthenticationManager.player_id
	if uid.is_empty():
		return false
	var key := (uid + CHAT_POLICY).sha256_text()
	if _accepted_by == key:
		return true
	var settings := ConfigFile.new()
	var path := "user://community_rules.cfg"
	if settings.load(path) == OK and settings.get_value("accepted", key, false):
		_accepted_by = key
		return true
	if is_instance_valid(_terms_dialog):
		return false
	var popup := ConfirmationDialog.new()
	_terms_dialog = popup
	add_child(popup)
	popup.title = LocalizationManager.t("community_title")
	popup.dialog_text = LocalizationManager.t("community_text")
	popup.dialog_autowrap = true
	popup.ok_button_text = LocalizationManager.t("community_accept")
	popup.add_button(LocalizationManager.t("privacy_rules"), true, "policy")
	popup.custom_action.connect(func(_action): OS.shell_open(NetworkManager.PRODUCTION_HTTP_URL + "/privacy"))
	popup.canceled.connect(popup.queue_free)
	popup.confirmed.connect(func():
		popup.queue_free()
		if AuthenticationManager.player_id != uid:
			return
		settings.set_value("accepted", key, true)
		settings.save(path)
		_accepted_by = key
		send_after_accept.call()
	)
	popup.popup_centered(Vector2i(490, 264))
	return false


func _ready() -> void:
	_http_friends = HTTPRequest.new()
	_http_clans = HTTPRequest.new()
	_http_trades = HTTPRequest.new()
	_http_cw_matches = HTTPRequest.new()
	_http_action = HTTPRequest.new()
	add_child(_http_friends)
	add_child(_http_clans)
	add_child(_http_trades)
	add_child(_http_cw_matches)
	add_child(_http_action)
	_http_friends.request_completed.connect(_on_friends_loaded)
	_http_clans.request_completed.connect(_on_clans_loaded)
	_http_trades.request_completed.connect(_on_trades_loaded)
	_http_cw_matches.request_completed.connect(_on_cw_matches_loaded)
	_http_action.request_completed.connect(_on_social_action_done)
	NetworkManager.message_received.connect(_on_ws_message)


func _auth_headers() -> PackedStringArray:
	return PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + AuthenticationManager.access_token,
	])


func send_room_chat(message_text: String) -> void:
	var clean := message_text.strip_edges()
	if clean.is_empty() or clean.length() > 160:
		return
	if not _may_send(send_room_chat.bind(clean)):
		return
	NetworkManager.send_message("CHAT_MESSAGE", {
		"channel": "room",
		"message": clean,
	})


func send_whisper_chat(target_player_id: String, message_text: String) -> void:
	var clean := message_text.strip_edges()
	if clean.is_empty() or target_player_id.is_empty():
		return
	if not _may_send(send_whisper_chat.bind(target_player_id, clean)):
		return
	NetworkManager.send_message("CHAT_MESSAGE", {
		"channel": "whisper",
		"target_player_id": target_player_id,
		"message": clean,
	})


func fetch_friends() -> void:
	if AuthenticationManager.access_token.is_empty() or _http_friends.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_friends.request(NetworkManager.http_base_url + "/api/v1/friends", _auth_headers())


func send_friend_request(target_user_id: String) -> void:
	_post_social("/api/v1/friends/request", {"target_user_id": target_user_id.strip_edges()})


func accept_friend_request(requester_user_id: String) -> void:
	_post_social("/api/v1/friends/accept", {"requester_user_id": requester_user_id})


func block_player(target_user_id: String) -> void:
	_post_social("/api/v1/friends/block", {"target_user_id": target_user_id})


func invite_friend_to_current_room(friend_user_id: String) -> void:
	_post_social("/api/v1/friends/invite", {
		"friend_user_id": friend_user_id,
		"room_id": RoomManager.current_room_id,
	})


func report_chat_message(reported_user_id: String, excerpt: String, reason: String = "inappropriate_chat") -> void:
	_post_social("/api/v1/chat/report", {
		"reported_user_id": reported_user_id,
		"room_id": RoomManager.current_room_id,
		"message_excerpt": excerpt,
		"reason": reason,
	})


func fetch_clans() -> void:
	if _http_clans.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_clans.request(NetworkManager.http_base_url + "/api/v1/clans")


func create_clan(tag: String, clan_name: String, description: String = "") -> void:
	_post_social("/api/v1/clans", {
		"tag": tag.strip_edges().to_upper(),
		"name": clan_name.strip_edges(),
		"description": description.strip_edges(),
	})


func join_clan(clan_id: String) -> void:
	_post_social("/api/v1/clans/join", {"clan_id": clan_id})


func leave_clan() -> void:
	_post_social("/api/v1/clans/leave", {})


func fetch_bait_trades() -> void:
	if AuthenticationManager.access_token.is_empty() or _http_trades.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_trades.request(NetworkManager.http_base_url + "/api/v1/social/bait-trades", _auth_headers())


func gift_bait(target_user_id: String, item_id: String, qty: int = 1, item_type: String = "bait_ingredient", note: String = "") -> void:
	_post_social("/api/v1/social/bait-gift", {
		"target_user_id": target_user_id.strip_edges(),
		"item_type": item_type,
		"item_id": item_id,
		"quantity": clampi(qty, 1, 20),
		"note": note,
	})


func create_bait_barter(target_user_id: String, offer_id: String, offer_qty: int, req_id: String, req_qty: int, offer_type: String = "bait_ingredient", req_type: String = "bait_ingredient") -> void:
	_post_social("/api/v1/social/bait-trade", {
		"target_user_id": target_user_id.strip_edges(),
		"offer_item_type": offer_type,
		"offer_item_id": offer_id,
		"offer_qty": clampi(offer_qty, 1, 20),
		"request_item_type": req_type,
		"request_item_id": req_id,
		"request_qty": clampi(req_qty, 1, 20),
	})


func accept_bait_barter(trade_id: String) -> void:
	_post_social("/api/v1/social/bait-trade/%s/accept" % trade_id, {})


func decline_bait_barter(trade_id: String) -> void:
	_post_social("/api/v1/social/bait-trade/%s/decline" % trade_id, {})


func fetch_clan_war_matches() -> void:
	if _http_cw_matches.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_cw_matches.request(NetworkManager.http_base_url + "/api/v1/clans/war/matches")


func create_clan_war_5v5(pond_id: String = "pond_bogor_vip", opponent_tag: String = "", duration_sec: int = 300) -> void:
	_post_social("/api/v1/clans/war/match", {
		"pond_id": pond_id,
		"opponent_clan_tag": opponent_tag.strip_edges().to_upper(),
		"duration_seconds": duration_sec,
	})


func _post_social(path: String, body: Dictionary) -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	_social_queue.append({"path": path, "body": body})
	_pump_social_queue()


func _pump_social_queue() -> void:
	if _social_inflight or _social_queue.is_empty() or AuthenticationManager.access_token.is_empty():
		return
	if _http_action.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var next_req: Dictionary = _social_queue.pop_front()
	_social_inflight = true
	var err := _http_action.request(
		NetworkManager.http_base_url + String(next_req["path"]),
		_auth_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(next_req["body"])
	)
	if err != OK:
		_social_inflight = false
		call_deferred("_pump_social_queue")


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	if msg_type == "CHAT_RECEIVED":
		chat_message_received.emit(
			String(payload.get("sender_id", "")),
			String(payload.get("display_name", "")),
			String(payload.get("clan_tag", "")),
			String(payload.get("channel", "room")),
			String(payload.get("message", ""))
		)
	elif msg_type == "INVITATION_RECEIVED":
		room_invitation_received.emit(payload)


func _on_friends_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		friends_list = parsed.get("friends", [])
		friends_updated.emit(friends_list)


func _on_clans_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		clans_list = parsed.get("clans", [])
		clans_updated.emit(clans_list)


func _on_trades_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		bait_trades = parsed.get("trades", [])
		bait_trades_updated.emit(bait_trades)


func _on_cw_matches_loaded(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		clan_war_matches = parsed.get("matches", [])
		clan_war_matches_updated.emit(clan_war_matches)


func _on_social_action_done(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	_social_inflight = false
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var d: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if code < 200 or code >= 300:
		var err_obj: Dictionary = d.get("error", {}) if typeof(d.get("error")) == TYPE_DICTIONARY else {}
		var err_code := String(err_obj.get("code", ""))
		var raw_msg := String(err_obj.get("message", "HTTP %d" % code))
		var emsg := LocalizationManager.translate_server_error(err_code, raw_msg) if (LocalizationManager != null and not err_code.is_empty()) else raw_msg
		social_feedback.emit(LocalizationManager.t("ctrl_http_fail_fmt", [emsg]) if LocalizationManager != null else ("Gagal: " + emsg))
		call_deferred("_pump_social_queue")
		return
	if typeof(d.get("room")) == TYPE_DICTIONARY and String(d["room"].get("room_type", "")) == "clan_war_5v5":
		var rid := String(d["room"].get("room_id", ""))
		if not rid.is_empty():
			RoomManager.join_direct_room(rid)
	if typeof(d.get("trade")) == TYPE_DICTIONARY:
		var tr: Dictionary = d["trade"]
		var st := String(tr.get("status", ""))
		var tt := String(tr.get("trade_type", ""))
		var fb_key := "barter_gift_ok" if tt == "gift" else ("barter_offer_ok" if st == "pending" else ("barter_accept_ok" if st == "completed" else "barter_decline_ok"))
		social_feedback.emit(LocalizationManager.t(fb_key) if LocalizationManager != null else "Berhasil!")
		InventoryController.fetch_inventory()
	else:
		social_feedback.emit(LocalizationManager.t("soc_action_ok") if LocalizationManager != null else "Aksi sosial berhasil!")
	fetch_friends()
	fetch_clans()
	fetch_bait_trades()
	fetch_clan_war_matches()
	call_deferred("_pump_social_queue")
