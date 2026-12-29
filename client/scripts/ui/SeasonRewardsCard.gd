extends RefCounted
class_name SeasonRewardsCard
## Modular Current Season Countdown & End-of-Season Rank Reward Claim card.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const Style := preload("res://scripts/ui/GalatamaStyle.gd")


static func build_into(parent: VBoxContainer) -> PanelContainer:
	var season: Dictionary = InventoryController.current_season_info if InventoryController != null else {}
	var pending: Array = InventoryController.pending_season_rewards if InventoryController != null else []

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.12, 0.10, 0.20, 0.95), 16, Color(0.98, 0.80, 0.28, 0.68), 2))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var s_name := String(season.get("season_name", "Musim Nusantara 1"))
	var rem_sec := maxi(0, int(season.get("remaining_sec", 0)))
	var rem_days := int(rem_sec / 86400)
	var rem_hrs := int((rem_sec % 86400) / 3600)

	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.modulate = Color(1.0, 0.88, 0.42)
	hdr.text = LocalizationManager.t("season_card_title", [s_name]) if LocalizationManager != null else ("Musim Aktif: %s" % s_name)
	v.add_child(hdr)

	var sub := Label.new()
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.84, 0.92, 0.98)
	if rem_sec > 0:
		sub.text = LocalizationManager.t("season_countdown_fmt", [rem_days, rem_hrs]) if LocalizationManager != null else ("Sisa waktu musim: %d hari %d jam · Reset otomatis + hadiah peringkat di akhir musim" % [rem_days, rem_hrs])
	else:
		sub.text = LocalizationManager.t("season_reset_hint") if LocalizationManager != null else "Hadiah akhir musim dibagikan otomatis sesuai tier rank (Pemula → Raja Galatama)."
	v.add_child(sub)

	for item in pending:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = item
		var sid := String(g.get("season_id", ""))
		var claimed := bool(g.get("claimed", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = Color(0.92, 0.98, 0.88)
		lbl.text = LocalizationManager.t("season_reward_row_fmt", [
			String(g.get("season_name", sid)),
			String(g.get("rank_tier", "Pemula")),
			int(g.get("reward_gold", 0)),
			int(g.get("reward_diamonds", 0)),
			int(g.get("reward_tickets", 0)),
		]) if LocalizationManager != null else ("%s (%s): +%dG +%dD +%d Tiket" % [
			String(g.get("season_name", sid)),
			String(g.get("rank_tier", "Pemula")),
			int(g.get("reward_gold", 0)),
			int(g.get("reward_diamonds", 0)),
			int(g.get("reward_tickets", 0)),
		])
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(132, 32)
		btn.disabled = claimed
		btn.text = (LocalizationManager.t("season_reward_claimed") if claimed else LocalizationManager.t("season_reward_claim_btn")) if LocalizationManager != null else ("Diklaim" if claimed else "Klaim Hadiah")
		Style.primary(btn)
		btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			if InventoryController != null:
				InventoryController.claim_season_end_reward(sid)
		)
		row.add_child(btn)

	return card
