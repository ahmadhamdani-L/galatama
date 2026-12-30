extends SceneTree
## Session changes must never authorize another user's chat or purchase.

class BillingStub extends RefCounted:
	var consumed: Array[String] = []

	func consume(token: String) -> void:
		consumed.append(token)


var checks := 0
var failures := 0
var sends := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var auth = root.get_node("AuthenticationManager")
	var inventory = root.get_node("InventoryController")
	var audio = root.get_node("AudioManager")
	_check(audio._streams.size() >= 32, "all audio references imported")
	var chat = load("res://scripts/social/ChatController.gd").new()
	root.add_child(chat)
	var accepted := func(): sends += 1
	var player := "qa-" + str(Time.get_ticks_usec())
	auth.player_id = player
	_check(not chat._may_send(accepted), "wait for agreement")
	var pending = chat._terms_dialog
	_check(is_instance_valid(pending), "dialog displayed")
	_check(not chat._may_send(accepted) and chat._terms_dialog == pending, "single dialog")
	auth.player_id = player + "b"
	pending.confirmed.emit()
	await process_frame
	_check(sends == 0, "stale agreement ignored")
	_check(not chat._may_send(accepted), "new player needs agreement")
	chat._terms_dialog.canceled.emit()
	await process_frame
	_check(sends == 0 and not chat._may_send(accepted), "cancel preserves gate")
	chat._terms_dialog.confirmed.emit()
	await process_frame
	_check(sends == 1 and chat._may_send(accepted), "send once on agreement")
	chat._accepted_by = ""
	_check(chat._may_send(accepted), "agreement persisted")
	auth.player_id = player
	_check(not chat._may_send(accepted), "agreement scoped to player")
	chat.queue_free()
	var billing := BillingStub.new()
	var sku := "com.galatama.vip_monthly"
	auth.access_token = "qa"
	inventory._billing_plugin = billing
	inventory._mut_inflight = true
	inventory._on_mobile_event("purchase", sku, "qa-token", "another-user")
	_check(inventory._mut_queue.is_empty(), "foreign purchase ignored")
	inventory._on_mobile_event("purchase", sku, "qa-token", player.sha256_text())
	_check(inventory._mut_queue.size() == 1 and billing.consumed.is_empty(), "receipt queued before consumption")
	var request = inventory._mut_queue.pop_front()
	var receipt := {"user_id": player, "product_sku": sku, "status": "pending"}
	for status in ["pending", "fulfilled"]:
		receipt.status = status
		inventory._active_mut_req = request
		inventory._on_mut_completed(0, 200, PackedStringArray(), JSON.stringify({"purchase": receipt}).to_utf8_buffer())
		_check(billing.consumed.size() == (1 if status == "fulfilled" else 0), "consumption after " + status)
	_check(billing.consumed == ["qa-token"], "correct token consumed")
	audio.set_process(false)
	for stream in audio.find_children("*", "AudioStreamPlayer", true, false):
		stream.stop()
	await create_timer(0.15).timeout
	print("RELEASE_MOBILE_QA checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
