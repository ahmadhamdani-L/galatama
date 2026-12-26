extends Node
## Synchronizes equipment catalog, owned gear, bait ingredients, Galatama Oplosan crafting, and shop purchases with the Go backend.

signal shop_catalog_loaded(catalog: Dictionary)
signal inventory_loaded(inventory: Dictionary, profile: Dictionary)
signal action_feedback(message: String)
signal bait_recipe_tested(test_result: Dictionary)
signal bait_crafted_success(crafted_bait: Dictionary, physics_profile: Dictionary)

var shop_catalog: Dictionary = {}
var owned_equipment: Array = []
var inventory_items: Array = []
var saved_recipes: Array = []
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
var _idemp_counter: int = 0


func _ready() -> void:
	_http_catalog = HTTPRequest.new()
	_http_inv = HTTPRequest.new()
	_http_mut = HTTPRequest.new()
	_http_test_bait = HTTPRequest.new()
	add_child(_http_catalog)
	add_child(_http_inv)
	add_child(_http_mut)
	add_child(_http_test_bait)
	_http_catalog.request_completed.connect(_on_catalog_completed)
	_http_inv.request_completed.connect(_on_inv_completed)
	_http_mut.request_completed.connect(_on_mut_completed)
	_http_test_bait.request_completed.connect(_on_test_bait_completed)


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


func fetch_shop_catalog() -> void:
	if _http_catalog.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_catalog.request(NetworkManager.http_base_url + "/api/v1/shop/catalog")


func fetch_inventory() -> void:
	if AuthenticationManager.access_token.is_empty() or _http_inv.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_inv.request(NetworkManager.http_base_url + "/api/v1/inventory", _auth_headers())


func buy_equipment(equipment_id: String, currency: String = "gold") -> void:
	_post_mutation("/api/v1/shop/buy-equipment", {
		"equipment_id": equipment_id,
		"currency": currency,
		"idempotency_key": _next_idempotency_key("buy_eq"),
	})


func equip_gear(equipment_id: String) -> void:
	_post_mutation("/api/v1/inventory/equip", {"equipment_id": equipment_id})


func buy_ingredient(ingredient_id: String, quantity: int = 3) -> void:
	_post_mutation("/api/v1/shop/buy-ingredient", {
		"ingredient_id": ingredient_id,
		"quantity": quantity,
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
	if AuthenticationManager.access_token.is_empty() or _http_test_bait.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_test_bait.request(
		NetworkManager.http_base_url + "/api/v1/baits/test",
		_auth_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify({
			"pond_id": pond_id,
			"ingredients": ingredients,
			"liquid_ratio": snappedf(liquid_ratio, 0.01),
			"knead_level": snappedf(knead_level, 0.01),
			"bait_size": bait_size,
		})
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


func _post_mutation(path: String, body: Dictionary) -> void:
	if AuthenticationManager.access_token.is_empty() or _http_mut.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_http_mut.request(
		NetworkManager.http_base_url + path,
		_auth_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)


func _on_catalog_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		shop_catalog = parsed
		shop_catalog_loaded.emit(shop_catalog)


func _on_inv_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	var inv: Dictionary = d.get("inventory", {})
	owned_equipment = inv.get("owned_equipment", [])
	inventory_items = inv.get("items", [])
	saved_recipes = inv.get("recipes", [])
	var prof: Dictionary = d.get("profile", {})
	if not prof.is_empty():
		apply_profile_loadout(prof)
	var curr: Dictionary = d.get("currencies", {})
	if not curr.is_empty():
		EconomyController.apply_server_balances(curr)
	inventory_loaded.emit(inv, prof)


func _on_mut_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var d: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	if code < 200 or code >= 300:
		var err_obj: Dictionary = d.get("error", {}) if typeof(d.get("error")) == TYPE_DICTIONARY else {}
		action_feedback.emit("Gagal: " + String(err_obj.get("message", "HTTP %d" % code)))
		return
	if typeof(d.get("currencies")) == TYPE_DICTIONARY:
		EconomyController.apply_server_balances(d["currencies"])
	if typeof(d.get("profile")) == TYPE_DICTIONARY:
		apply_profile_loadout(d["profile"])
	if typeof(d.get("crafted_bait")) == TYPE_DICTIONARY:
		var c_bait: Dictionary = d["crafted_bait"]
		var p_prof: Dictionary = d.get("physics_profile", {}) if typeof(d.get("physics_profile")) == TYPE_DICTIONARY else {}
		equipped_loadout["bait_id"] = String(c_bait.get("item_id", equipped_loadout["bait_id"]))
		bait_crafted_success.emit(c_bait, p_prof)
	action_feedback.emit("Berhasil diperbarui di server!")
	fetch_inventory()


func _on_test_bait_completed(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY:
		bait_recipe_tested.emit(parsed)
