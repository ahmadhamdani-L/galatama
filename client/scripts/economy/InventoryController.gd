extends Node
## Synchronizes equipment catalog, owned gear, bait ingredients, Galatama Oplosan crafting, and shop purchases with the Go backend.
## Uses a FIFO HTTP mutation queue so rapid mobile taps never drop, debounced live recipe preview requests,
## automatic 401 JWT refresh recovery, and Android native Google Play Billing / AdMob plugin bridges.

signal shop_catalog_loaded(catalog: Dictionary)
signal inventory_loaded(inventory: Dictionary, profile: Dictionary)
signal action_feedback(message: String)
signal bait_recipe_tested(test_result: Dictionary)
signal bait_crafted_success(crafted_bait: Dictionary, physics_profile: Dictionary)
signal retention_updated(retention: Dictionary, ad_ticket_status: Dictionary)
signal season_pass_updated(season_pass: Dictionary)
signal season_info_updated(season_info: Dictionary, pending_rewards: Array)
signal pond_presets_updated()
signal clan_war_updated(entries: Array)
signal ad_reward_requested(placement: String, custom_data: String)
signal interstitial_shown(reason: String)

const PRESET_SAVE_PATH := "user://pond_loadout_presets.cfg"
const LAST_RECIPE_SAVE_PATH := "user://last_bait_recipe.cfg"
const AD_PACING_SAVE_PATH := "user://galatama_ads.cfg"
const AdMobCfg := preload("res://scripts/monetization/AdMobConfig.gd")

var shop_catalog: Dictionary = {}
var owned_equipment: Array = []
var inventory_items: Array = []
var saved_recipes: Array = []
var retention_status: Dictionary = {}
var season_pass_status: Dictionary = {}
var current_season_info: Dictionary = {}
var pending_season_rewards: Array = []
var pond_loadout_presets: Dictionary = {} # pond_id -> {rod_id, reel_id, line_id, hook_id, bait_id}
var auto_apply_pond_preset: bool = true
var last_crafted_recipe: Dictionary = {} # {recipe_name, ingredients, liquid_ratio, knead_level, bait_size, target_species}
var clan_war_entries: Array = []
var ad_ticket_status: Dictionary = {
	"ads_watched_toward_next": 0,
	"ads_required_per_ticket": 2,
	"tickets_earned_today": 0,
	"daily_ticket_cap": 6,
	"remaining_tickets_today": 6,
	"double_catch_used_today": 0,
	"double_catch_cap": 6,
	"free_repair_used_today": 0,
	"free_repair_cap": 5,
	"double_daily_used_today": 0,
	"double_daily_cap": 4,
	"emergency_bait_used_today": 0,
	"emergency_bait_cap": 3,
	"vip_ad_free": false,
}
var ad_session_count: int = 1
var _last_interstitial_unix: float = 0.0
var equipped_loadout: Dictionary = {
	"rod_id": "rod_bamboo_starter",
	"reel_id": "reel_spin_1000",
	"line_id": "line_mono_6lb",
	"hook_id": "hook_carbon_s6",
	"bait_id": "bait_pelet_standar",
}

var _http_catalog: HTTPRequest
var _http_inv: HTTPRequest
var _http_mut: HTTPRequest
var _http_test_bait: HTTPRequest
var _http_ret: HTTPRequest
var _http_sp: HTTPRequest
var _http_season: HTTPRequest
var _http_cw: HTTPRequest
var _idemp_counter: int = 0

var _mut_queue: Array[Dictionary] = []
var _mut_inflight: bool = false
var _active_mut_req: Dictionary = {}
var _pending_inv_refresh: bool = false
var _pending_test_bait_body: String = ""
var _billing_plugin: Object = null
var _admob_plugin: Object = null


func _ready() -> void:
	_http_catalog = HTTPRequest.new()
	_http_inv = HTTPRequest.new()
	_http_mut = HTTPRequest.new()
	_http_test_bait = HTTPRequest.new()
	_http_ret = HTTPRequest.new()
	_http_sp = HTTPRequest.new()
	_http_season = HTTPRequest.new()
	_http_cw = HTTPRequest.new()
	for h in [_http_catalog, _http_inv, _http_mut, _http_test_bait, _http_ret, _http_sp, _http_season, _http_cw]:
		h.timeout = 10.0
		add_child(h)
	_http_sp.request_completed.connect(_on_sp_completed)
	_http_season.request_completed.connect(_on_season_completed)
	_http_cw.request_completed.connect(_on_cw_completed)
	_http_catalog.request_completed.connect(_on_catalog_completed)
	_http_inv.request_completed.connect(_on_inv_completed)
	_http_mut.request_completed.connect(_on_mut_completed)
	_http_test_bait.request_completed.connect(_on_test_bait_completed)
	_http_ret.request_completed.connect(_on_ret_completed)
	_load_pond_loadout_presets()
	_load_last_crafted_recipe()
	_load_ad_pacing_state()
	_init_native_mobile_plugins()


func _init_native_mobile_plugins() -> void:
	if Engine.has_singleton("GodotGooglePlayBilling"):
		_billing_plugin = Engine.get_singleton("GodotGooglePlayBilling")
		if _billing_plugin != null and _billing_plugin.has_signal("purchases_updated"):
			_billing_plugin.connect("purchases_updated", _on_native_purchases_updated)
		if _billing_plugin != null and _billing_plugin.has_method("startConnection"):
			_billing_plugin.call("startConnection")
	if Engine.has_singleton("PoingGodotAdMob"):
		_admob_plugin = Engine.get_singleton("PoingGodotAdMob")
	elif Engine.has_singleton("AdmobPlugin"):
		_admob_plugin = Engine.get_singleton("AdmobPlugin")
	if _admob_plugin != null:
		if _admob_plugin.has_method("initialize"):
			_admob_plugin.call("initialize")
		if _admob_plugin.has_signal("on_user_earned_reward"):
			_admob_plugin.connect("on_user_earned_reward", _on_admob_reward_earned)
		if _admob_plugin.has_signal("on_rewarded_ad_closed"):
			_admob_plugin.connect("on_rewarded_ad_closed", _on_admob_ad_closed)
		if _admob_plugin.has_signal("on_interstitial_ad_closed"):
			_admob_plugin.connect("on_interstitial_ad_closed", _on_admob_interstitial_closed)
		call_deferred("_preload_rewarded_ad")
		call_deferred("_preload_interstitial_ad")


func _load_ad_pacing_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AD_PACING_SAVE_PATH) == OK:
		ad_session_count = maxi(0, int(cfg.get_value("ads", "session_count", 0))) + 1
		_last_interstitial_unix = float(cfg.get_value("ads", "last_interstitial_unix", 0.0))
	else:
		ad_session_count = 1
		_last_interstitial_unix = 0.0
	_save_ad_pacing_state()


func _save_ad_pacing_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ads", "session_count", ad_session_count)
	cfg.set_value("ads", "last_interstitial_unix", _last_interstitial_unix)
	cfg.save(AD_PACING_SAVE_PATH)


func has_native_google_play_billing() -> bool:
	return _billing_plugin != null


func has_native_admob() -> bool:
	return _admob_plugin != null


func get_admob_app_id() -> String:
	return AdMobCfg.get_app_id()


func get_active_rewarded_unit_id(force_production: bool = false, placement: String = "ticket_progress") -> String:
	return AdMobCfg.get_active_rewarded_unit_id(force_production, placement)


func get_active_interstitial_unit_id(force_production: bool = false) -> String:
	return AdMobCfg.get_active_interstitial_unit_id(force_production)


func is_vip_ad_free() -> bool:
	if bool(ad_ticket_status.get("vip_ad_free", false)):
		return true
	if AuthenticationManager != null and typeof(AuthenticationManager.profile_data) == TYPE_DICTIONARY:
		return int(AuthenticationManager.profile_data.get("vip_tier", 0)) > 0
	return false


func get_ad_remaining(placement: String) -> int:
	match placement:
		AdMobCfg.PLACEMENT_TICKET:
			return maxi(0, int(ad_ticket_status.get("remaining_tickets_today", 6)))
		AdMobCfg.PLACEMENT_DOUBLE_CATCH:
			return maxi(0, int(ad_ticket_status.get("double_catch_cap", 6)) - int(ad_ticket_status.get("double_catch_used_today", 0)))
		AdMobCfg.PLACEMENT_FREE_REPAIR:
			return maxi(0, int(ad_ticket_status.get("free_repair_cap", 5)) - int(ad_ticket_status.get("free_repair_used_today", 0)))
		AdMobCfg.PLACEMENT_DOUBLE_DAILY:
			return maxi(0, int(ad_ticket_status.get("double_daily_cap", 4)) - int(ad_ticket_status.get("double_daily_used_today", 0)))
		AdMobCfg.PLACEMENT_EMERGENCY_BAIT:
			return maxi(0, int(ad_ticket_status.get("emergency_bait_cap", 3)) - int(ad_ticket_status.get("emergency_bait_used_today", 0)))
	return 1


func _preload_rewarded_ad(placement: String = "ticket_progress") -> void:
	if _admob_plugin == null:
		return
	var unit_id := AdMobCfg.get_active_rewarded_unit_id(false, placement)
	if _admob_plugin.has_method("load_rewarded_ad"):
		_admob_plugin.call("load_rewarded_ad", unit_id)
	elif _admob_plugin.has_method("load_rewarded"):
		_admob_plugin.call("load_rewarded", unit_id)


func _preload_interstitial_ad() -> void:
	if _admob_plugin == null or is_vip_ad_free() or not AdMobCfg.is_interstitial_configured():
		return
	var unit_id := AdMobCfg.get_active_interstitial_unit_id()
	if _admob_plugin.has_method("load_interstitial_ad"):
		_admob_plugin.call("load_interstitial_ad", unit_id)
	elif _admob_plugin.has_method("load_interstitial"):
		_admob_plugin.call("load_interstitial", unit_id)


func _on_admob_reward_earned(_reward_type = "", _reward_amount = 1) -> void:
	# Authoritative reward is credited by Google AdMob SSV -> /api/v1/ads/admob/ssv; refresh client status.
	fetch_retention_status()
	fetch_inventory()


func _on_admob_ad_closed() -> void:
	fetch_retention_status()
	fetch_inventory()
	call_deferred("_preload_rewarded_ad")


func _on_admob_interstitial_closed() -> void:
	call_deferred("_preload_interstitial_ad")


func watch_rewarded_ad_for_ticket() -> bool:
	return watch_rewarded_ad(AdMobCfg.PLACEMENT_TICKET)


func watch_rewarded_ad(placement: String, param: String = "") -> bool:
	if get_ad_remaining(placement) <= 0:
		action_feedback.emit(LocalizationManager.t("ad_daily_cap_reached") if LocalizationManager != null else "Batas iklan harian untuk hadiah ini sudah tercapai. Kembali lagi besok!")
		return false
	var custom_data := placement if param.strip_edges().is_empty() else ("%s:%s" % [placement, param.strip_edges()])
	var unit_id := AdMobCfg.get_active_rewarded_unit_id(false, placement)
	var uid := AuthenticationManager.player_id if AuthenticationManager != null else ""
	ad_reward_requested.emit(placement, custom_data)
	if _admob_plugin != null:
		if _admob_plugin.has_method("set_server_side_verification_options"):
			_admob_plugin.call("set_server_side_verification_options", uid, custom_data)
		if _admob_plugin.has_method("show_rewarded_ad"):
			_admob_plugin.call("show_rewarded_ad", unit_id)
			action_feedback.emit(LocalizationManager.t("ad_reward_playing") if LocalizationManager != null else "🎬 Memutar iklan Rewarded AdMob... Tonton sampai selesai untuk klaim hadiah!")
			return true
		elif _admob_plugin.has_method("show_rewarded"):
			_admob_plugin.call("show_rewarded")
			action_feedback.emit(LocalizationManager.t("ad_reward_playing") if LocalizationManager != null else "🎬 Memutar iklan Rewarded AdMob... Tonton sampai selesai untuk klaim hadiah!")
			return true
	action_feedback.emit(LocalizationManager.t("ad_reward_android_only") if LocalizationManager != null else "Iklan AdMob aktif pada build Android dengan plugin Google Mobile Ads terpasang.")
	return false


func can_show_polite_interstitial(now_unix: float = -1.0) -> bool:
	if is_vip_ad_free():
		return false
	if ad_session_count < AdMobCfg.INTERSTITIAL_MIN_SESSIONS:
		return false
	if not AdMobCfg.is_interstitial_configured():
		return false
	var ts := now_unix if now_unix >= 0.0 else Time.get_unix_time_from_system()
	if _last_interstitial_unix > 0.0 and (ts - _last_interstitial_unix) < AdMobCfg.INTERSTITIAL_COOLDOWN_SEC:
		return false
	return true


func maybe_show_polite_interstitial(reason: String = "post_podium_lobby", now_unix: float = -1.0) -> bool:
	if not can_show_polite_interstitial(now_unix):
		return false
	var ts := now_unix if now_unix >= 0.0 else Time.get_unix_time_from_system()
	_last_interstitial_unix = ts
	_save_ad_pacing_state()
	if _admob_plugin != null:
		var unit_id := AdMobCfg.get_active_interstitial_unit_id()
		if _admob_plugin.has_method("show_interstitial_ad"):
			_admob_plugin.call("show_interstitial_ad", unit_id)
		elif _admob_plugin.has_method("show_interstitial"):
			_admob_plugin.call("show_interstitial")
	interstitial_shown.emit(reason)
	return true


func get_equipped_rod_durability_pct() -> int:
	var rod_id := String(equipped_loadout.get("rod_id", "rod_bamboo_starter"))
	var max_dur := 100
	var eq_list: Array = shop_catalog.get("equipment", [])
	for item in eq_list:
		if typeof(item) == TYPE_DICTIONARY and String(item.get("id", "")) == rod_id:
			max_dur = maxi(1, int(item.get("durability_max", 100)))
			break
	for o in owned_equipment:
		if typeof(o) == TYPE_DICTIONARY and String(o.get("equipment_id", "")) == rod_id:
			var cur := int(o.get("durability_current", max_dur))
			return clampi(int(round(float(cur) / float(max_dur) * 100.0)), 0, 100)
	return 100


func fetch_retention_status() -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	if _http_ret.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_ret.request(NetworkManager.http_base_url + "/api/v1/retention/status", _auth_headers())


func claim_daily_checkin() -> void:
	_post_mutation("/api/v1/retention/daily-checkin", {})


func claim_daily_quest(quest_id: String) -> void:
	_post_mutation("/api/v1/retention/claim-quest", {"quest_id": quest_id})


func fetch_season_pass() -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	if _http_sp.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_sp.request(NetworkManager.http_base_url + "/api/v1/season-pass/status", _auth_headers())


func fetch_current_season() -> void:
	if _http_season == null or _http_season.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var hdrs := _auth_headers() if not AuthenticationManager.access_token.is_empty() else PackedStringArray()
	_http_season.request(NetworkManager.http_base_url + "/api/v1/season/current", hdrs)


func claim_season_end_reward(season_id: String = "") -> void:
	_post_mutation("/api/v1/season/claim-reward", {"season_id": season_id})


func _on_season_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	if typeof(d.get("season")) == TYPE_DICTIONARY:
		current_season_info = d["season"]
	if typeof(d.get("pending_rewards")) == TYPE_ARRAY:
		pending_season_rewards = d["pending_rewards"]
	season_info_updated.emit(current_season_info, pending_season_rewards)


func _load_last_crafted_recipe() -> void:
	last_crafted_recipe.clear()
	var cfg := ConfigFile.new()
	if cfg.load(LAST_RECIPE_SAVE_PATH) != OK:
		return
	var ings = cfg.get_value("recipe", "ingredients", {})
	if typeof(ings) != TYPE_DICTIONARY or (ings as Dictionary).is_empty():
		return
	last_crafted_recipe = {
		"recipe_name": String(cfg.get_value("recipe", "recipe_name", "Racikan Favorit")),
		"ingredients": ings,
		"liquid_ratio": float(cfg.get_value("recipe", "liquid_ratio", 0.50)),
		"knead_level": float(cfg.get_value("recipe", "knead_level", 0.55)),
		"bait_size": String(cfg.get_value("recipe", "bait_size", "medium")),
		"target_species": String(cfg.get_value("recipe", "target_species", "lele_master")),
	}


func save_last_crafted_recipe(recipe_name: String, ingredients: Dictionary, liquid_ratio: float, knead_level: float, bait_size: String, target_species: String = "lele_master") -> void:
	if ingredients.is_empty():
		return
	last_crafted_recipe = {
		"recipe_name": recipe_name,
		"ingredients": ingredients.duplicate(true),
		"liquid_ratio": liquid_ratio,
		"knead_level": knead_level,
		"bait_size": bait_size,
		"target_species": target_species,
	}
	var cfg := ConfigFile.new()
	for k in last_crafted_recipe.keys():
		cfg.set_value("recipe", String(k), last_crafted_recipe[k])
	cfg.save(LAST_RECIPE_SAVE_PATH)


func has_last_crafted_recipe() -> bool:
	return not last_crafted_recipe.is_empty() and typeof(last_crafted_recipe.get("ingredients")) == TYPE_DICTIONARY and not (last_crafted_recipe["ingredients"] as Dictionary).is_empty()


func quick_recraft_last_bait() -> bool:
	if not has_last_crafted_recipe():
		return false
	var r := last_crafted_recipe
	craft_oplosan_detailed(
		String(r.get("recipe_name", "Racikan Favorit")),
		r["ingredients"],
		float(r.get("liquid_ratio", 0.50)),
		float(r.get("knead_level", 0.55)),
		String(r.get("bait_size", "medium")),
		String(r.get("target_species", "lele_master"))
	)
	return true


func _load_pond_loadout_presets() -> void:
	pond_loadout_presets.clear()
	var cfg := ConfigFile.new()
	if cfg.load(PRESET_SAVE_PATH) != OK:
		return
	auto_apply_pond_preset = bool(cfg.get_value("settings", "auto_apply", true))
	for sec in cfg.get_sections():
		if sec == "settings":
			continue
		pond_loadout_presets[sec] = {
			"rod_id": String(cfg.get_value(sec, "rod_id", "rod_bamboo_starter")),
			"reel_id": String(cfg.get_value(sec, "reel_id", "reel_spin_1000")),
			"line_id": String(cfg.get_value(sec, "line_id", "line_mono_6lb")),
			"hook_id": String(cfg.get_value(sec, "hook_id", "hook_carbon_s6")),
			"bait_id": String(cfg.get_value(sec, "bait_id", "bait_pelet_standar")),
		}


func _save_pond_loadout_presets() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "auto_apply", auto_apply_pond_preset)
	for pid in pond_loadout_presets.keys():
		var p: Dictionary = pond_loadout_presets[pid]
		for k in ["rod_id", "reel_id", "line_id", "hook_id", "bait_id"]:
			cfg.set_value(String(pid), k, String(p.get(k, "")))
	cfg.save(PRESET_SAVE_PATH)


func set_auto_apply_pond_preset(enabled: bool) -> void:
	auto_apply_pond_preset = enabled
	_save_pond_loadout_presets()
	pond_presets_updated.emit()


func save_pond_loadout_preset(pond_id: String) -> Dictionary:
	var pid := pond_id.strip_edges()
	if pid.is_empty():
		pid = "pond_jakarta_lele"
	var snap := {
		"rod_id": String(equipped_loadout.get("rod_id", "rod_bamboo_starter")),
		"reel_id": String(equipped_loadout.get("reel_id", "reel_spin_1000")),
		"line_id": String(equipped_loadout.get("line_id", "line_mono_6lb")),
		"hook_id": String(equipped_loadout.get("hook_id", "hook_carbon_s6")),
		"bait_id": String(equipped_loadout.get("bait_id", "bait_pelet_standar")),
	}
	pond_loadout_presets[pid] = snap
	_save_pond_loadout_presets()
	pond_presets_updated.emit()
	if AnalyticsManager != null:
		AnalyticsManager.track_event("preset_saved", {"pond_id": pid})
	action_feedback.emit(LocalizationManager.t("preset_saved_ok", [pid]) if LocalizationManager != null else ("Preset perlengkapan disimpan untuk %s!" % pid))
	return snap


func has_pond_loadout_preset(pond_id: String) -> bool:
	return pond_loadout_presets.has(pond_id)


func get_pond_loadout_preset(pond_id: String) -> Dictionary:
	if pond_loadout_presets.has(pond_id):
		return (pond_loadout_presets[pond_id] as Dictionary).duplicate(true)
	return {}


func apply_pond_loadout_preset(pond_id: String, silent: bool = false) -> bool:
	if not pond_loadout_presets.has(pond_id):
		return false
	var preset: Dictionary = pond_loadout_presets[pond_id]
	var online := (AuthenticationManager != null and not AuthenticationManager.access_token.is_empty())
	for slot_key in ["rod_id", "reel_id", "line_id", "hook_id"]:
		var eq_id := String(preset.get(slot_key, ""))
		if eq_id.is_empty() or eq_id == String(equipped_loadout.get(slot_key, "")):
			continue
		equipped_loadout[slot_key] = eq_id
		if online:
			equip_gear(eq_id)
	var bait_id := String(preset.get("bait_id", ""))
	if not bait_id.is_empty() and bait_id != String(equipped_loadout.get("bait_id", "")):
		equipped_loadout["bait_id"] = bait_id
		if online:
			equip_bait(bait_id)
	pond_presets_updated.emit()
	if AnalyticsManager != null:
		AnalyticsManager.track_event("preset_applied", {"pond_id": pond_id})
	if not silent:
		action_feedback.emit(LocalizationManager.t("preset_applied_ok", [pond_id]) if LocalizationManager != null else ("Preset perlengkapan %s aktif!" % pond_id))
	return true


func claim_season_pass_tier(tier: int, track: String = "free") -> void:
	_post_mutation("/api/v1/season-pass/claim", {"tier": tier, "track": track})


func fetch_clan_war() -> void:
	if _http_cw.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_cw.request(NetworkManager.http_base_url + "/api/v1/clans/war")


func _on_sp_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("season_pass")) == TYPE_DICTIONARY:
		season_pass_status = parsed["season_pass"]
		season_pass_updated.emit(season_pass_status)


func _on_cw_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("entries")) == TYPE_ARRAY:
		clan_war_entries = parsed["entries"]
		clan_war_updated.emit(clan_war_entries)


func _on_ret_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	if typeof(d.get("retention")) == TYPE_DICTIONARY:
		retention_status = d["retention"]
	if typeof(d.get("ad_ticket_status")) == TYPE_DICTIONARY:
		ad_ticket_status = d["ad_ticket_status"]
	retention_updated.emit(retention_status, ad_ticket_status)


func purchase_google_play_sku(product_sku: String) -> void:
	if _billing_plugin != null and _billing_plugin.has_method("purchase"):
		_billing_plugin.call("purchase", product_sku)
		action_feedback.emit(LocalizationManager.t("ctrl_billing_opening", [product_sku]) if LocalizationManager != null else ("Membuka Google Play Billing (%s)..." % product_sku))
	else:
		action_feedback.emit(LocalizationManager.t("ctrl_billing_android") if LocalizationManager != null else "Google Play Billing hanya aktif pada perangkat Android resmi.")


func _on_native_purchases_updated(purchases: Array) -> void:
	for item in purchases:
		if typeof(item) == TYPE_DICTIONARY:
			var p: Dictionary = item
			var sku := String(p.get("sku", ""))
			if sku.is_empty() and typeof(p.get("skus")) == TYPE_ARRAY and not (p["skus"] as Array).is_empty():
				sku = String((p["skus"] as Array)[0])
			var tok := String(p.get("purchase_token", ""))
			if not sku.is_empty() and not tok.is_empty():
				verify_google_play_purchase(sku, tok)


func _auth_headers() -> PackedStringArray:
	return PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + AuthenticationManager.access_token,
	])


func _next_idempotency_key(prefix: String) -> String:
	_idemp_counter += 1
	return "%s_%s_%d_%d" % [prefix, AuthenticationManager.player_id, int(Time.get_unix_time_from_system() * 1000.0), _idemp_counter]


func apply_profile_loadout(profile: Dictionary) -> void:
	equipped_loadout["rod_id"] = String(profile.get("equipped_rod_id", equipped_loadout["rod_id"]))
	equipped_loadout["reel_id"] = String(profile.get("equipped_reel_id", equipped_loadout["reel_id"]))
	equipped_loadout["line_id"] = String(profile.get("equipped_line_id", equipped_loadout["line_id"]))
	equipped_loadout["hook_id"] = String(profile.get("equipped_hook_id", equipped_loadout["hook_id"]))
	equipped_loadout["bait_id"] = String(profile.get("equipped_bait_id", equipped_loadout["bait_id"]))


func get_ingredient_stock(ingredient_id: String) -> int:
	for st in inventory_items:
		if typeof(st) == TYPE_DICTIONARY and String(st.get("item_type", "")) == "bait_ingredient" and String(st.get("item_id", "")) == ingredient_id:
			return int(st.get("quantity", 0))
	return 0


func fetch_shop_catalog() -> void:
	if _http_catalog.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_catalog.request(NetworkManager.http_base_url + "/api/v1/shop/catalog")


func fetch_inventory() -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	if _http_inv.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_pending_inv_refresh = true
		return
	_pending_inv_refresh = false
	_http_inv.request(NetworkManager.http_base_url + "/api/v1/inventory", _auth_headers())


func buy_equipment(equipment_id: String, currency: String = "gold") -> void:
	_post_mutation("/api/v1/shop/buy-equipment", {
		"equipment_id": equipment_id,
		"currency": currency,
		"idempotency_key": _next_idempotency_key("buy_eq"),
	})


func repair_equipment(equipment_id: String) -> void:
	_post_mutation("/api/v1/shop/repair-equipment", {
		"equipment_id": equipment_id,
		"idempotency_key": _next_idempotency_key("rep_eq"),
	})


func equip_gear(equipment_id: String) -> void:
	_post_mutation("/api/v1/inventory/equip", {"equipment_id": equipment_id})


func buy_ingredient(ingredient_id: String, quantity: int = 1) -> void:
	_post_mutation("/api/v1/shop/buy-ingredient", {
		"ingredient_id": ingredient_id,
		"quantity": maxi(1, quantity),
		"idempotency_key": _next_idempotency_key("buy_ing"),
	})


func craft_oplosan(recipe_name: String, ingredients: Dictionary, target_species: String = "lele_master") -> void:
	craft_oplosan_detailed(recipe_name, ingredients, 0.50, 0.55, "medium", target_species)


func craft_oplosan_detailed(
	recipe_name: String,
	ingredients: Dictionary,
	liquid_ratio: float = 0.50,
	knead_level: float = 0.55,
	bait_size: String = "medium",
	target_species: String = "lele_master"
) -> void:
	_post_mutation("/api/v1/baits/craft", {
		"recipe_name": recipe_name,
		"ingredients": ingredients,
		"liquid_ratio": snappedf(liquid_ratio, 0.01),
		"knead_level": snappedf(knead_level, 0.01),
		"bait_size": bait_size,
		"target_species": target_species,
		"save_recipe": true,
	})


func test_bait_recipe(
	pond_id: String,
	ingredients: Dictionary,
	liquid_ratio: float = 0.50,
	knead_level: float = 0.55,
	bait_size: String = "medium"
) -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	var body_json := JSON.stringify({
		"pond_id": pond_id,
		"ingredients": ingredients,
		"liquid_ratio": snappedf(liquid_ratio, 0.01),
		"knead_level": snappedf(knead_level, 0.01),
		"bait_size": bait_size,
	})
	if _http_test_bait.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_pending_test_bait_body = body_json
		return
	_pending_test_bait_body = ""
	_http_test_bait.request(
		NetworkManager.http_base_url + "/api/v1/baits/test",
		_auth_headers(),
		HTTPClient.METHOD_POST,
		body_json
	)


func equip_bait(bait_id: String) -> void:
	_post_mutation("/api/v1/inventory/equip-bait", {"bait_id": bait_id})


func buy_tickets(count: int = 1, currency: String = "gold") -> void:
	_post_mutation("/api/v1/shop/buy-tickets", {
		"count": count,
		"currency": currency,
		"idempotency_key": _next_idempotency_key("buy_tix"),
	})


func buy_vip(days: int = 7) -> void:
	_post_mutation("/api/v1/shop/buy-vip", {
		"days": days,
		"idempotency_key": _next_idempotency_key("buy_vip"),
	})


func verify_google_play_purchase(product_sku: String, purchase_token: String) -> void:
	_post_mutation("/api/v1/billing/google/verify", {
		"product_sku": product_sku,
		"purchase_token": purchase_token.strip_edges(),
	})


func is_mutation_idle() -> bool:
	return not _mut_inflight and _mut_queue.is_empty() and _http_mut.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED


func _post_mutation(path: String, body: Dictionary) -> void:
	if AuthenticationManager.access_token.is_empty():
		return
	_mut_queue.append({"path": path, "body": body})
	_pump_mut_queue()


func _pump_mut_queue() -> void:
	if _mut_inflight or _mut_queue.is_empty() or AuthenticationManager.access_token.is_empty():
		return
	if _http_mut.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var next_req: Dictionary = _mut_queue.pop_front()
	_active_mut_req = next_req
	_mut_inflight = true
	var err := _http_mut.request(
		NetworkManager.http_base_url + String(next_req["path"]),
		_auth_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(next_req["body"])
	)
	if err != OK:
		_mut_inflight = false
		_active_mut_req = {}
		call_deferred("_pump_mut_queue")


func _on_catalog_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		shop_catalog = parsed
		shop_catalog_loaded.emit(shop_catalog)


func _on_inv_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code == 401 and not AuthenticationManager.refresh_token.is_empty():
		AuthenticationManager.refresh_session()
		return
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	var inv: Dictionary = d.get("inventory", {}) if typeof(d.get("inventory")) == TYPE_DICTIONARY else {}
	owned_equipment = inv.get("owned_equipment", []) if typeof(inv.get("owned_equipment")) == TYPE_ARRAY else []
	inventory_items = inv.get("items", []) if typeof(inv.get("items")) == TYPE_ARRAY else []
	saved_recipes = inv.get("recipes", []) if typeof(inv.get("recipes")) == TYPE_ARRAY else []
	var prof: Dictionary = d.get("profile", {})
	if not prof.is_empty():
		apply_profile_loadout(prof)
	var curr: Dictionary = d.get("currencies", {})
	if not curr.is_empty():
		EconomyController.apply_server_balances(curr)
	inventory_loaded.emit(inv, prof)
	if _pending_inv_refresh:
		call_deferred("fetch_inventory")


func _on_mut_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	_mut_inflight = false
	var last_req: Dictionary = _active_mut_req
	_active_mut_req = {}
	if code == 401:
		if not last_req.is_empty() and not bool(last_req.get("_retried_401", false)):
			last_req["_retried_401"] = true
			_mut_queue.push_front(last_req)
		action_feedback.emit(LocalizationManager.t("ctrl_http_fail_fmt", ["HTTP 401"]) if LocalizationManager != null else "Sesi berakhir (401) — menyegarkan sesi...")
		if not AuthenticationManager.refresh_token.is_empty():
			AuthenticationManager.refresh_session()
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var d: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if code < 200 or code >= 300:
		var err_obj: Dictionary = d.get("error", {}) if typeof(d.get("error")) == TYPE_DICTIONARY else {}
		var emsg := String(err_obj.get("message", "HTTP %d" % code))
		action_feedback.emit(LocalizationManager.t("ctrl_http_fail_fmt", [emsg]) if LocalizationManager != null else ("Gagal: " + emsg))
		call_deferred("_pump_mut_queue")
		return
	if typeof(parsed) != TYPE_DICTIONARY or d.is_empty():
		action_feedback.emit(LocalizationManager.t("ctrl_http_fail_fmt", ["Empty response"]) if LocalizationManager != null else "Gagal: respons server kosong atau tidak valid")
		call_deferred("_pump_mut_queue")
		return
	if typeof(d.get("currencies")) == TYPE_DICTIONARY:
		EconomyController.apply_server_balances(d["currencies"])
	if typeof(d.get("profile")) == TYPE_DICTIONARY:
		apply_profile_loadout(d["profile"])
	if typeof(d.get("item")) == TYPE_DICTIONARY:
		var bought_st: Dictionary = d["item"]
		_upsert_local_stack(bought_st)
	if typeof(d.get("crafted_bait")) == TYPE_DICTIONARY:
		var c_bait: Dictionary = d["crafted_bait"]
		_upsert_local_stack(c_bait)
		var p_prof: Dictionary = d.get("physics_profile", {}) if typeof(d.get("physics_profile")) == TYPE_DICTIONARY else {}
		equipped_loadout["bait_id"] = String(c_bait.get("item_id", equipped_loadout["bait_id"]))
		var recipe = d.get("recipe")
		if recipe is Dictionary and recipe.has("bait_item_id"):
			saved_recipes = saved_recipes.filter(func(entry): return entry.get("bait_item_id") != recipe.bait_item_id)
			saved_recipes.append(recipe)
		bait_crafted_success.emit(c_bait, p_prof)
	if typeof(d.get("retention")) == TYPE_DICTIONARY:
		retention_status = d["retention"]
		retention_updated.emit(retention_status, ad_ticket_status)
	if typeof(d.get("season_pass")) == TYPE_DICTIONARY:
		season_pass_status = d["season_pass"]
		season_pass_updated.emit(season_pass_status)
	action_feedback.emit(LocalizationManager.t("server_synced_ok") if LocalizationManager != null else "Berhasil diperbarui di server!")
	fetch_inventory()
	call_deferred("_pump_mut_queue")


func _upsert_local_stack(stack: Dictionary) -> void:
	var it_type := String(stack.get("item_type", ""))
	var it_id := String(stack.get("item_id", ""))
	if it_type.is_empty() or it_id.is_empty():
		return
	for i in range(inventory_items.size()):
		if typeof(inventory_items[i]) == TYPE_DICTIONARY:
			var cur: Dictionary = inventory_items[i]
			if String(cur.get("item_type", "")) == it_type and String(cur.get("item_id", "")) == it_id:
				inventory_items[i] = stack
				return
	inventory_items.append(stack)


func _on_test_bait_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code == 200:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			bait_recipe_tested.emit(parsed)
	if not _pending_test_bait_body.is_empty() and _http_test_bait.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		var next_body := _pending_test_bait_body
		_pending_test_bait_body = ""
		_http_test_bait.request(
			NetworkManager.http_base_url + "/api/v1/baits/test",
			_auth_headers(),
			HTTPClient.METHOD_POST,
			next_body
		)
