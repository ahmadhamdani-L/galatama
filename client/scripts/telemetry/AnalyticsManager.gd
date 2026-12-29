extends Node
## Client Analytics Funnel, Crash/Error Telemetry & Push Notification (FCM) Registration Bridge.
## Batches lightweight gameplay funnel events to POST /api/v1/telemetry/events, captures client errors,
## and bridges Android native FirebaseMessaging / FirebaseCrashlytics singletons when present.

const APP_VERSION := "1.1.0"
const FLUSH_INTERVAL_SEC := 8.0
const MAX_QUEUE := 40

signal telemetry_flushed(accepted: int)
signal push_token_registered(success: bool)

var _queue: Array[Dictionary] = []
var _http_tel: HTTPRequest
var _http_push: HTTPRequest
var _flush_timer: float = 0.0
var _fcm_plugin: Object = null
var _crashlytics_plugin: Object = null
var _cached_push_token: String = ""
var _sent_milestones: Dictionary = {}


func _ready() -> void:
	_http_tel = HTTPRequest.new()
	_http_tel.timeout = 6.0
	add_child(_http_tel)
	_http_tel.request_completed.connect(_on_tel_completed)

	_http_push = HTTPRequest.new()
	_http_push.timeout = 6.0
	add_child(_http_push)
	_http_push.request_completed.connect(_on_push_completed)

	_init_native_firebase_bridges()
	if AuthenticationManager != null and AuthenticationManager.has_signal("auth_succeeded"):
		AuthenticationManager.auth_succeeded.connect(_on_auth_succeeded)
	track_event("app_launch", {"os": OS.get_name(), "locale": OS.get_locale()})


func _init_native_firebase_bridges() -> void:
	if Engine.has_singleton("FirebaseMessaging"):
		_fcm_plugin = Engine.get_singleton("FirebaseMessaging")
		if _fcm_plugin != null and _fcm_plugin.has_signal("token_received"):
			_fcm_plugin.connect("token_received", _on_native_fcm_token)
		if _fcm_plugin != null and _fcm_plugin.has_method("getToken"):
			var tok = _fcm_plugin.call("getToken")
			if typeof(tok) == TYPE_STRING and not String(tok).is_empty():
				_cached_push_token = String(tok)
	if Engine.has_singleton("FirebaseCrashlytics"):
		_crashlytics_plugin = Engine.get_singleton("FirebaseCrashlytics")


func has_native_fcm() -> bool:
	return _fcm_plugin != null


func has_native_crashlytics() -> bool:
	return _crashlytics_plugin != null


func _on_native_fcm_token(token: String) -> void:
	_cached_push_token = token.strip_edges()
	if not _cached_push_token.is_empty() and AuthenticationManager != null and not AuthenticationManager.access_token.is_empty():
		register_push_token(_cached_push_token)


func _on_auth_succeeded(_profile: Dictionary) -> void:
	var prov := String(AuthenticationManager.user_data.get("auth_provider", "guest")) if AuthenticationManager != null else "guest"
	track_event("login_success", {"provider": prov})
	if not _cached_push_token.is_empty():
		register_push_token(_cached_push_token)


func register_push_token(token: String, platform: String = "") -> void:
	var clean_tok := token.strip_edges()
	if clean_tok.length() < 12:
		return
	_cached_push_token = clean_tok
	if AuthenticationManager == null or AuthenticationManager.access_token.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		return
	if _http_push.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var plat := platform.strip_edges().to_lower()
	if plat.is_empty():
		plat = OS.get_name().to_lower()
	var body := {
		"platform": plat,
		"token": clean_tok,
		"locale": LocalizationManager.current_lang if LocalizationManager != null else "id",
		"app_version": APP_VERSION,
	}
	var hdrs := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + AuthenticationManager.access_token,
	])
	_http_push.request(NetworkManager.http_base_url + "/api/v1/devices/push-token", hdrs, HTTPClient.METHOD_POST, JSON.stringify(body))


func track_event(event_name: String, metadata: Dictionary = {}, once_per_session: bool = false) -> void:
	var clean := event_name.strip_edges()
	if clean.is_empty():
		return
	if once_per_session:
		if _sent_milestones.has(clean):
			return
		_sent_milestones[clean] = true
	_enqueue({
		"category": "funnel",
		"event_name": clean,
		"platform": OS.get_name().to_lower(),
		"app_version": APP_VERSION,
		"metadata": metadata,
	})


func report_error(source: String, message: String, stack: String = "") -> void:
	if _crashlytics_plugin != null and _crashlytics_plugin.has_method("recordException"):
		_crashlytics_plugin.call("recordException", "%s: %s" % [source, message])
	_enqueue({
		"category": "error",
		"event_name": "client_error",
		"platform": OS.get_name().to_lower(),
		"app_version": APP_VERSION,
		"error_message": ("%s: %s" % [source, message]).substr(0, 480),
		"stack_trace": stack.substr(0, 1800),
	})
	flush_now()


func _enqueue(ev: Dictionary) -> void:
	if _queue.size() >= MAX_QUEUE:
		_queue.pop_front()
	_queue.append(ev)


func _process(delta: float) -> void:
	if _queue.is_empty():
		return
	_flush_timer += delta
	if _flush_timer >= FLUSH_INTERVAL_SEC:
		_flush_timer = 0.0
		flush_now()


func flush_now() -> void:
	if _queue.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		# Keep queue clean in headless QA without triggering network errors
		_queue.clear()
		return
	if NetworkManager == null or NetworkManager.http_base_url.is_empty():
		return
	if _http_tel.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var batch := _queue.duplicate()
	_queue.clear()
	var hdrs := PackedStringArray(["Content-Type: application/json"])
	if AuthenticationManager != null and not AuthenticationManager.access_token.is_empty():
		hdrs.append("Authorization: Bearer " + AuthenticationManager.access_token)
	_http_tel.request(
		NetworkManager.http_base_url + "/api/v1/telemetry/events",
		hdrs,
		HTTPClient.METHOD_POST,
		JSON.stringify({"events": batch})
	)


func _on_tel_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code >= 200 and code < 300:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			telemetry_flushed.emit(int(parsed.get("accepted", 0)))


func _on_push_completed(_res: int, code: int, _hdrs: PackedStringArray, _body: PackedByteArray) -> void:
	push_token_registered.emit(code >= 200 and code < 300)
