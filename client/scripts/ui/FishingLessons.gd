extends RefCounted
## Each situation gives the player a choice, then explains the field cue and recovery.
## Keys double as failure codes from FishingController and the room server.
## All text resolves through LocalizationManager across all 5 languages (id/en/th/vi/pt).

const CASES := [
	["fish_rejected_bait_empty", 0],
	["bait_dissolved", 1],
	["early_strike", 0],
	["bite_missed", 1],
	["hook_slipped_oversized_bait", 0],
	["hook_pulled_slack", 1],
	["hook_pulled_forced", 1],
	["line_snapped", 0],
	["bawal_teeth_cut", 1],
	["rod_snapped", 0],
	["neighbor_tangle", 0],
	["foul_hook", 1],
]

const EXTRA_CODES := [
	"strike_too_strong",
	"fish_escaped",
	"line_retrieved",
	"rod_worn_out",
	"illegal_bait",
]


static func _loc() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		return tree.root.get_node_or_null("LocalizationManager")
	return null


static func _t(key: String) -> String:
	var loc := _loc()
	return loc.t(key) if loc != null else key


static func get_case(index: int) -> Dictionary:
	var idx := clampi(index, 0, CASES.size() - 1)
	var code: String = String(CASES[idx][0])
	var ans: int = int(CASES[idx][1])
	return {
		"code": code,
		"title": _t("lesson_%s_t" % code),
		"question": _t("lesson_%s_q" % code),
		"opt_a": _t("lesson_%s_a" % code),
		"opt_b": _t("lesson_%s_b" % code),
		"correct": ans,
		"explanation": _t("lesson_%s_e" % code),
	}


static func help_for(code: String) -> Array:
	code = {
		"false_rub_missed": "early_strike",
		"late_strike": "bite_missed",
		"late_strike_spit": "bite_missed",
		"rod_overload_mismatch": "rod_snapped",
		"line_overtension": "line_snapped",
		"fish_rejected_bait": "fish_rejected_bait_empty",
		"bait_unsuitable_30s": "fish_rejected_bait_empty",
	}.get(code, code)
	if code in EXTRA_CODES:
		return [_t("lesson_%s_t" % code), _t("lesson_%s_e" % code)]
	for item in CASES:
		if String(item[0]) == code:
			return [_t("lesson_%s_t" % code), _t("lesson_%s_e" % code)]
	return []
