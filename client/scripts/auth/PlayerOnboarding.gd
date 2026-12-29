extends Node
## Installation identity is public and local. Only the auth service issues account credentials.
signal identity_changed

var local_id := ""
var online_id := ""
var status := ""
var review_index := 0
var auto_start := false
var saved := true
var _path := ""


func _ready() -> void:
	AuthenticationManager.guest_prepared.connect(_on_guest_prepared)
	AuthenticationManager.auth_succeeded.connect(func(_profile): _on_guest_prepared(AuthenticationManager.player_id))
	AuthenticationManager.account_deleted.connect(_on_deleted)


func begin_launch() -> void:
	load_profile()
	auto_start = status in ["new", "learning", "review"]
	if saved and auto_start and online_id.is_empty() and not AuthenticationManager.has_account_file():
		AuthenticationManager.prepare_guest(default_name())


func load_profile() -> void:
	if not _path.is_empty():
		return
	var slot := AuthenticationManager.profile_slot
	_path = "user://galatama_start_%s.cfg" % slot.sha256_text().left(16)
	var cfg := ConfigFile.new()
	if cfg.load(_path) == OK:
		local_id = String(cfg.get_value("player", "local_id", ""))
		status = String(cfg.get_value("tutorial", "status", "new"))
		review_index = maxi(0, int(cfg.get_value("tutorial", "review", 0)))
	online_id = AuthenticationManager.saved_player_id()
	if local_id.is_empty():
		var digits := Crypto.new().generate_random_bytes(6).hex_encode().to_upper()
		local_id = "GT-%s-%s-%s" % [digits.left(4), digits.substr(4, 4), digits.right(4)]
		var old := ConfigFile.new()
		var legacy := slot == "default" and old.load("user://galatama_tutorial.cfg") == OK and bool(old.get_value("tutorial", "completed", false))
		checkpoint("existing" if legacy or AuthenticationManager.has_account_file() else "new")


func checkpoint(next: String, index := 0) -> void:
	status = next
	review_index = index
	var cfg := ConfigFile.new()
	cfg.set_value("player", "local_id", local_id)
	cfg.set_value("tutorial", "status", status)
	cfg.set_value("tutorial", "review", review_index)
	saved = cfg.save(_path) == OK
	if not saved:
		push_warning("ID dan progres latihan belum tersimpan.")
		identity_changed.emit()


func default_name() -> String:
	var pref := LocalizationManager.t("default_angler_prefix") if LocalizationManager != null else "Pemancing"
	return pref + local_id.right(4)


func _on_guest_prepared(id: String) -> void:
	online_id = id
	identity_changed.emit()


func _on_deleted() -> void:
	online_id = ""
	identity_changed.emit()
