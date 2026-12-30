extends Node
## Persistent WebSocket client implementing Galatama Protocol v1.
## Handles envelope framing, sequence numbers, RTT measurement, and exponential-backoff session reconnect.

signal socket_connected()
signal socket_disconnected(reason: String)
signal socket_authenticated(payload: Dictionary)
signal message_received(msg_type: String, payload: Dictionary, envelope: Dictionary)
signal protocol_error(code: String, message: String, req_id: String)
signal latency_updated(rtt_ms: int)

const PROTOCOL_VERSION: int = 1
var client_version: String = ProjectSettings.get_setting("application/config/version")
const PING_INTERVAL_SEC: float = 3.0
const MAX_RECONNECT_DELAY_SEC: float = 12.0

const PRODUCTION_HTTP_URL: String = "https://31-56-43-121.sslip.io"
const PRODUCTION_WS_URL: String = "wss://31-56-43-121.sslip.io/ws"

var http_base_url: String = PRODUCTION_HTTP_URL
var ws_url: String = PRODUCTION_WS_URL

var _socket: WebSocketPeer = WebSocketPeer.new()
var _was_open: bool = false
var _is_authenticated: bool = false
var _should_maintain_connection: bool = false
var _access_token: String = ""
var _resume_token: String = ""
var _seq: int = 0
var _req_counter: int = 0
var _ping_timer: float = 0.0
var _reconnect_timer: float = 0.0
var _reconnect_attempt: int = 0
var last_rtt_ms: int = 0


func _ready() -> void:
	_socket.inbound_buffer_size = 262144
	_socket.outbound_buffer_size = 131072
	_parse_cli_overrides()


func _parse_cli_overrides() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			configure_server_url(arg.trim_prefix("--server="))


func configure_server_url(base_http: String) -> void:
	if not OS.is_debug_build() or OS.get_name() == "Android":
		return
	var clean := base_http.strip_edges().trim_suffix("/")
	if clean.is_empty():
		return
	http_base_url = clean
	if clean.begins_with("https://"):
		ws_url = "wss://" + clean.trim_prefix("https://") + "/ws"
	elif clean.begins_with("http://"):
		ws_url = "ws://" + clean.trim_prefix("http://") + "/ws"


func connect_with_token(access_token: String, resume_token: String = "") -> Error:
	if not resume_token.is_empty():
		_resume_token = resume_token
	if _should_maintain_connection and _access_token == access_token and _socket.get_ready_state() in [WebSocketPeer.STATE_CONNECTING, WebSocketPeer.STATE_OPEN]:
		return OK
	_access_token = access_token
	_should_maintain_connection = true
	_reconnect_attempt = 0
	return _open_socket()


func set_resume_token(token: String, room_id: String = "") -> void:
	_resume_token = token
	AuthenticationManager.save_resume_session(token, room_id)


func get_resume_token() -> String:
	if not _resume_token.is_empty():
		return _resume_token
	_resume_token = AuthenticationManager.load_valid_resume_token(65)
	return _resume_token


func is_socket_authenticated() -> bool:
	return _was_open and _is_authenticated


func disconnect_cleanly() -> void:
	_should_maintain_connection = false
	_is_authenticated = false
	_was_open = false
	if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN or _socket.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		_socket.close(1000, "client_logout")


func _open_socket() -> Error:
	if _socket.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_socket = WebSocketPeer.new()
		_socket.inbound_buffer_size = 262144
		_socket.outbound_buffer_size = 131072
	_is_authenticated = false
	_was_open = false
	return _socket.connect_to_url(ws_url)


func _process(delta: float) -> void:
	_socket.poll()
	var state := _socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_reconnect_attempt = 0
			_ping_timer = 0.0
			socket_connected.emit()
			if not _access_token.is_empty():
				send_authenticate(_access_token, _resume_token)

		while _socket.get_available_packet_count() > 0:
			var raw_text := _socket.get_packet().get_string_from_utf8()
			_handle_inbound_frame(raw_text)

		_ping_timer += delta
		if _ping_timer >= PING_INTERVAL_SEC:
			_ping_timer = 0.0
			send_message("PING", {"client_ts": int(Time.get_unix_time_from_system() * 1000.0)})

	elif state == WebSocketPeer.STATE_CLOSED:
		if _was_open:
			_was_open = false
			_is_authenticated = false
			var reason := _socket.get_close_reason()
			if reason.is_empty():
				reason = "connection_lost"
			socket_disconnected.emit(reason)

		if _should_maintain_connection and not _access_token.is_empty():
			_reconnect_timer -= delta
			if _reconnect_timer <= 0.0:
				_reconnect_attempt += 1
				_reconnect_timer = minf(MAX_RECONNECT_DELAY_SEC, pow(1.6, float(_reconnect_attempt)))
				_open_socket()


func send_authenticate(token: String, resume_tok: String = "") -> String:
	return send_message("AUTHENTICATE", {
		"token": token,
		"client_version": client_version,
		"resume_token": resume_tok,
	})


func next_sequence() -> int:
	_seq += 1
	return _seq


func send_message(msg_type: String, payload: Dictionary = {}, custom_seq: int = -1) -> String:
	if _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ""
	_req_counter += 1
	var req_id := "r_%d" % _req_counter
	var seq_val := custom_seq if custom_seq >= 0 else next_sequence()
	var envelope := {
		"v": PROTOCOL_VERSION,
		"type": msg_type,
		"req_id": req_id,
		"seq": seq_val,
		"ts": int(Time.get_unix_time_from_system() * 1000.0),
		"payload": payload,
	}
	_socket.send_text(JSON.stringify(envelope))
	return req_id


func _handle_inbound_frame(raw_text: String) -> void:
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var env: Dictionary = parsed
	if int(env.get("v", 0)) != PROTOCOL_VERSION:
		return

	var msg_type := String(env.get("type", ""))
	var req_id := String(env.get("req_id", ""))
	var payload: Dictionary = env.get("payload", {}) if typeof(env.get("payload", {})) == TYPE_DICTIONARY else {}

	match msg_type:
		"AUTHENTICATED":
			_is_authenticated = true
			socket_authenticated.emit(payload)
		"PONG":
			var client_ts := int(payload.get("client_ts", 0))
			if client_ts > 0:
				var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
				last_rtt_ms = maxi(0, now_ms - client_ts)
				latency_updated.emit(last_rtt_ms)
		"ERROR":
			var err_code := String(payload.get("code", "ERR_UNKNOWN"))
			if err_code == "ERR_AUTH_FAILED" and not AuthenticationManager.refresh_token.is_empty():
				AuthenticationManager.refresh_session()
			var raw_msg := String(payload.get("message", "unknown protocol error"))
			var m_args: Array = payload.get("message_args", []) if typeof(payload.get("message_args")) == TYPE_ARRAY else []
			var loc_msg := LocalizationManager.translate_server_error(err_code, raw_msg, m_args) if (LocalizationManager != null and LocalizationManager.has_method("translate_server_error")) else raw_msg
			protocol_error.emit(
				err_code,
				loc_msg,
				req_id
			)
		_:
			message_received.emit(msg_type, payload, env)
