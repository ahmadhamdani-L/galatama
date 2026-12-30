extends Node
## Global multi-language localization manager supporting Indonesia (id), English (en),
## plus high-growth global freshwater fishing markets: Thai (th), Vietnamese (vi), and Portuguese BR (pt).
## Installs a cross-platform SystemFont fallback (Thai/Vietnamese/Latin Unicode) onto ThemeDB.fallback_font
## so every language renders crisply with zero missing glyphs on both desktop and Android.

signal language_changed(lang_code: String)

const SAVE_PATH := "user://galatama_lang.cfg"
const SUPPORTED_LANGS := [
	{"code": "id", "badge": "ID", "label": "ID · Indonesia", "name": "Bahasa Indonesia"},
	{"code": "en", "badge": "EN", "label": "EN · English", "name": "English"},
	{"code": "th", "badge": "TH", "label": "TH · ไทย", "name": "ภาษาไทย"},
	{"code": "vi", "badge": "VI", "label": "VI · Tiếng Việt", "name": "Tiếng Việt"},
	{"code": "pt", "badge": "PT", "label": "PT · Português", "name": "Português (BR)"},
]

var current_lang: String = "id"
var _unicode_fallback_font: SystemFont = null

var STRINGS: Dictionary = {}


func _load_all_locales() -> void:
	for item in SUPPORTED_LANGS:
		var code := String(item["code"])
		var path := "res://assets/locales/%s.json" % code
		if FileAccess.file_exists(path):
			var raw := FileAccess.get_file_as_string(path)
			var parsed = JSON.parse_string(raw)
			if typeof(parsed) == TYPE_DICTIONARY:
				STRINGS[code] = parsed
				continue
		STRINGS[code] = {}


func _ready() -> void:
	_load_all_locales()
	_install_multilingual_font_fallbacks()
	_load_saved_lang()


func _install_multilingual_font_fallbacks() -> void:
	# Cross-platform Thai, Vietnamese, Latin & Emoji fallback chain (macOS Thonburi/Arial Unicode + Android Noto Sans Thai/Roboto)
	_unicode_fallback_font = SystemFont.new()
	_unicode_fallback_font.font_names = PackedStringArray([
		"Noto Sans",
		"Noto Sans Thai",
		"Thonburi",
		"Thonburi UI",
		"Arial Unicode MS",
		"Roboto",
		"SF Pro Text",
		"Helvetica Neue",
		"DejaVu Sans",
		"sans-serif",
	])
	_unicode_fallback_font.multichannel_signed_distance_field = false
	var fb := ThemeDB.fallback_font
	if fb is FontFile:
		var ff := fb as FontFile
		var existing: Array[Font] = ff.fallbacks
		if not existing.has(_unicode_fallback_font):
			existing.append(_unicode_fallback_font)
			ff.fallbacks = existing
	elif fb is FontVariation:
		var fv := fb as FontVariation
		var existing2: Array[Font] = fv.fallbacks
		if not existing2.has(_unicode_fallback_font):
			existing2.append(_unicode_fallback_font)
			fv.fallbacks = existing2


func get_fallback_font() -> Font:
	if _unicode_fallback_font != null:
		return _unicode_fallback_font
	return ThemeDB.fallback_font


func _load_saved_lang() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		var saved := String(cfg.get_value("i18n", "lang", "id"))
		if STRINGS.has(saved):
			current_lang = saved
			return
	var sys_loc := OS.get_locale().to_lower()
	if sys_loc.begins_with("id"):
		current_lang = "id"
	elif sys_loc.begins_with("th"):
		current_lang = "th"
	elif sys_loc.begins_with("vi"):
		current_lang = "vi"
	elif sys_loc.begins_with("pt"):
		current_lang = "pt"
	else:
		current_lang = "id"


func set_language(lang_code: String) -> void:
	var clean := lang_code.strip_edges().to_lower()
	if not STRINGS.has(clean):
		clean = "en"
	if current_lang == clean:
		return
	current_lang = clean
	var cfg := ConfigFile.new()
	cfg.set_value("i18n", "lang", current_lang)
	cfg.save(SAVE_PATH)
	language_changed.emit(current_lang)


func cycle_language() -> String:
	var idx := 0
	for i in range(SUPPORTED_LANGS.size()):
		if String(SUPPORTED_LANGS[i]["code"]) == current_lang:
			idx = i
			break
	var next_code := String(SUPPORTED_LANGS[(idx + 1) % SUPPORTED_LANGS.size()]["code"])
	set_language(next_code)
	return next_code


func get_current_badge() -> String:
	for item in SUPPORTED_LANGS:
		if String(item["code"]) == current_lang:
			return String(item["label"])
	return "ID · Indonesia"


func t(key: String, fmt_args: Array = []) -> String:
	var raw: String = key
	if STRINGS.has(current_lang) and (STRINGS[current_lang] as Dictionary).has(key):
		raw = String((STRINGS[current_lang] as Dictionary)[key])
	elif (STRINGS["en"] as Dictionary).has(key):
		raw = String((STRINGS["en"] as Dictionary)[key])
	elif (STRINGS["id"] as Dictionary).has(key):
		raw = String((STRINGS["id"] as Dictionary)[key])
	if fmt_args.is_empty():
		return raw
	return raw % fmt_args


func translate_chemistry(val: String) -> String:
	if current_lang == "id":
		return val
	const CHEM_5 := {
		"Amis Daging Tajam": {"en": "Sharp Savory Meat", "th": "คาวเนื้อจัด", "vi": "Tanh Thịt Đậm", "pt": "Carne Intensa"},
		"Amis Gurih Tajam": {"en": "Sharp Fishy Savory", "th": "คาวมันเข้มข้น", "vi": "Tanh Béo Đậm", "pt": "Peixe Intenso"},
		"Gurih Manis": {"en": "Savory Sweet", "th": "หอมหวานมัน", "vi": "Béo Ngọt Thơm", "pt": "Doce Saboroso"},
		"Gurih Standar": {"en": "Standard Savory", "th": "หอมมันมาตรฐาน", "vi": "Thơm Béo Cơ Bản", "pt": "Sabor Padrão"},
		"Gurih Deho Wangi": {"en": "Fragrant Deho Tuna", "th": "หอมทูน่าเดโฮ", "vi": "Thơm Cá Ngừ Deho", "pt": "Atum Deho Aromático"},
		"Gurih Kacang Mede": {"en": "Roasted Cashew Savory", "th": "หอมเม็ดมะม่วงคั่ว", "vi": "Thơm Hạt Điều Rang", "pt": "Castanha Torrada"},
		"Santan Wangi Lembut": {"en": "Creamy Coconut Sweet", "th": "หอมกะทิละมุน", "vi": "Thơm Nước Cốt Dừa", "pt": "Coco Cremoso"},
		"Manis Wangi": {"en": "Sweet Fragrant", "th": "หอมหวาน", "vi": "Ngọt Thơm", "pt": "Doce Aromático"},
		"Hambar Pelet Polos": {"en": "Plain Bland Pellet", "th": "เหยื่อเม็ดจืด", "vi": "Cám Nhạt Đơn Thuần", "pt": "Ração Sem Aroma"},
		"Hambar Tepung Polos": {"en": "Bland Plain Flour", "th": "แป้งเปล่าจืด", "vi": "Bột Trắng Nhạt", "pt": "Farinha Pura"},
		"Overdosis Essen (Terlalu Menyengat)": {"en": "Essence Overdose (Too Harsh)", "th": "หัวเชื้อแรงเกินไป", "vi": "Quá Liều Tinh Mùi", "pt": "Excesso de Essência"},
		"Lembut": {"en": "Soft Dough", "th": "นุ่มเนียน", "vi": "Mềm Dẻo", "pt": "Massa Macia"},
		"Kalis Padat": {"en": "Firm Dough", "th": "เหนียวแน่น", "vi": "Chắc Dẻo", "pt": "Massa Firme"},
		"Lengket Liat": {"en": "Sticky Chewy", "th": "เหนียวหนึบ", "vi": "Dai Dính", "pt": "Pegajosa"},
		"Butiran Pelet": {"en": "Pellet Grain", "th": "เม็ดหยาบ", "vi": "Hạt Cám", "pt": "Granulada"},
		"Bulir Kasar": {"en": "Coarse Grain", "th": "เนื้อหยาบ", "vi": "Hạt Thô", "pt": "Grossa"},
		"Remah Mudah Hancur": {"en": "Crumbly (Breaks Fast)", "th": "ร่วนแตกง่าย", "vi": "Bở Dễ Tan", "pt": "Farelo Solto"},
		"Sangat Kuat": {"en": "Very Strong", "th": "แน่นมาก", "vi": "Rất Chắc", "pt": "Muito Forte"},
		"Baik": {"en": "Good", "th": "ดี", "vi": "Tốt", "pt": "Boa"},
		"Cukup": {"en": "Fair", "th": "พอใช้", "vi": "Trung Bình", "pt": "Regular"},
		"Rapuh": {"en": "Fragile", "th": "แตกง่าย", "vi": "Dễ Vỡ", "pt": "Frágil"},
		"Tinggi (Spesialis)": {"en": "High (Specialist)", "th": "สูง (สูตรเฉพาะ)", "vi": "Cao (Chuyên Dụng)", "pt": "Alta (Especialista)"},
		"Tinggi": {"en": "High", "th": "สูง", "vi": "Cao", "pt": "Alta"},
		"Sedang": {"en": "Medium", "th": "ปานกลาง", "vi": "Vừa", "pt": "Média"},
		"Rendah": {"en": "Low", "th": "ต่ำ", "vi": "Thấp", "pt": "Baixa"},
		"Sangat Rendah (Ditolak Ikan)": {"en": "Very Low (Refused)", "th": "ต่ำมาก (ปลาเมิน)", "vi": "Rất Thấp (Cá Chê)", "pt": "Muito Baixa (Recusada)"},
		"Sangat Rendah (Ditolak)": {"en": "Very Low (Refused)", "th": "ต่ำมาก (ปลาเมิน)", "vi": "Rất Thấp (Cá Chê)", "pt": "Muito Baixa (Recusada)"},
	}
	if CHEM_5.has(val):
		var m: Dictionary = CHEM_5[val]
		if m.has(current_lang):
			return String(m[current_lang])
		return String(m["en"])
	return val


func format_weight_kg(weight_kg: float, upper: bool = false) -> String:
	var rounded: float = floor(maxf(0.0, weight_kg) * 100.0 + 0.500001) / 100.0
	var s := "%.2f" % rounded
	if current_lang in ["id", "vi", "pt"]:
		s = s.replace(".", ",")
	if current_lang == "th":
		return "%s กก." % s
	return "%s %s" % [s, "KG" if upper else "kg"]


func translate_checkin_label(raw: String) -> String:
	if current_lang == "id":
		return raw
	var s := raw
	match current_lang:
		"th":
			s = s.replace("Gold", "ทอง").replace("Tiket", "ตั๋ว").replace("Berlian", "เพชร")
		"vi":
			s = s.replace("Gold", "Vàng").replace("Tiket", "Vé").replace("Berlian", "Kim Cương")
		"pt":
			s = s.replace("Gold", "Ouro").replace("Tiket", "Ingresso").replace("Berlian", "Diamantes")
		_:
			s = s.replace("Tiket", "Ticket").replace("Berlian", "Gems")
	return s


func translate_species_list(raw_list: String) -> String:
	if current_lang == "id":
		return raw_list
	var parts := raw_list.split(",")
	var out: PackedStringArray = []
	const SP_MAP := {
		"Lele": {"en": "Catfish", "th": "ปลาดุก", "vi": "Cá Trê", "pt": "Bagre"},
		"Bawal": {"en": "Pacu", "th": "ปลาเปคู", "vi": "Cá Chim", "pt": "Pacu"},
		"Patin": {"en": "Pangasius", "th": "ปลาสวาย", "vi": "Cá Tra", "pt": "Panga"},
		"Ikan Mas": {"en": "Carp", "th": "ปลาไน", "vi": "Cá Chép", "pt": "Carpa"},
		"Mas Babon": {"en": "Trophy Carp", "th": "ปลาไนยักษ์", "vi": "Cá Chép Khủng", "pt": "Carpa Gigante"},
	}
	for p in parts:
		var k := p.strip_edges()
		if SP_MAP.has(k):
			var m: Dictionary = SP_MAP[k]
			out.append(String(m.get(current_lang, m["en"])))
		else:
			out.append(k)
	return ", ".join(out)


func translate_recipe_advice(raw_adv: String) -> String:
	if current_lang == "id" or raw_adv.is_empty():
		return raw_adv
	if "OVERDOSIS" in raw_adv:
		match current_lang:
			"th": return "⚠ หัวเชื้อแรงเกินไป! ปลาจะเมินไม่กินเหยื่อ"
			"vi": return "⚠ QUÁ LIỀU TINH MÙI! Cá sẽ ngửi rồi bỏ đi."
			"pt": return "⚠ EXCESSO DE ESSÊNCIA! Os peixes vão recusar."
			_: return "⚠ ESSENCE OVERDOSE! Fish will refuse this bait."
	if "Tepung polos" in raw_adv:
		match current_lang:
			"th": return "แป้งเปล่าจืดเกินไป — ปลาไม่ยอมกินเหยื่อ!"
			"vi": return "Bột trắng quá nhạt — cá sẽ không chịu cắn câu!"
			"pt": return "Farinha pura sem aroma — os peixes ignoram!"
			_: return "Plain bland flour — fish will not strike!"
	if "rapuh" in raw_adv:
		match current_lang:
			"th": return "เหยื่อร่วนเกินไป — แตกหลุดง่ายก่อนปลากิน"
			"vi": return "Mồi quá bở — dễ tan rã trước khi cá ăn."
			"pt": return "Massa muito solta — desmancha rápido na água."
			_: return "Dough too crumbly — breaks apart before fish eat."
	if "Kurang disukai: Lele" in raw_adv:
		match current_lang:
			"th": return "ไม่ถูกใจปลาดุก เหมาะกับปลาสวาย & ปลาไน"
			"vi": return "Ít hợp Cá Trê. Rất hợp Cá Tra & Cá Chép."
			"pt": return "Fraca para Bagre. Ótima para Panga e Carpa."
			_: return "Disliked by Catfish. Great for Pangasius & Carp."
	if "Kurang disukai: Ikan Mas" in raw_adv:
		match current_lang:
			"th": return "ไม่ถูกใจปลาไน เหมาะมากสำหรับปลาดุกยักษ์!"
			"vi": return "Ít hợp Cá Chép. Cực nhạy cho Cá Trê Khủng!"
			"pt": return "Fraca para Carpa. Excelente para Bagre Gigante!"
			_: return "Disliked by Carp. Awesome for Trophy Catfish!"
	return raw_adv


func translate_ingredient_name(ing_id: String, fallback: String) -> String:
	if current_lang == "id":
		return fallback
	const ING_5 := {
		"ing_pelet_halus": {"en": "Pellet", "th": "เหยื่อเม็ด", "vi": "Cám Cá", "pt": "Ração"},
		"ing_tepung_pengikat": {"en": "Flour", "th": "แป้งเหนียว", "vi": "Bột Dính", "pt": "Farinha"},
		"ing_essen_lele": {"en": "Catfish Ess.", "th": "หัวเชื้อดุก", "vi": "Tinh Trê", "pt": "Ess. Bagre"},
		"ing_cacing_kalung": {"en": "Worm/Liver", "th": "ไส้เดือน/ตับ", "vi": "Giun/Gan", "pt": "Minhoca"},
		"ing_tuna_deho": {"en": "Deho Tuna", "th": "ทูน่าเดโฮ", "vi": "Cá Ngừ Deho", "pt": "Atum Deho"},
		"ing_kacang_mede": {"en": "Cashew", "th": "มะม่วงหิมพานต์", "vi": "Hạt Điều", "pt": "Castanha"},
		"ing_roti_santan": {"en": "Coco Bread", "th": "ขนมปังกะทิ", "vi": "Bánh Dừa", "pt": "Pão Coco"},
		"ing_kroto_kristal": {"en": "Ant Eggs", "th": "ไข่มดแดง", "vi": "Trứng Kiến", "pt": "Ovos Form."},
		"ing_jagung_manis": {"en": "Sweet Corn", "th": "ข้าวโพด", "vi": "Ngô Ngọt", "pt": "Milho"},
		"ing_vanili_wangi": {"en": "Vanilla", "th": "วานิลลา", "vi": "Vani", "pt": "Baunilha"},
		"ing_pelet_super": {"en": "Super Pellet", "th": "เหยื่อซุปเปอร์", "vi": "Cám Siêu Cấp", "pt": "Super Ração"},
		"ing_essen_pandan": {"en": "Pandan Ess.", "th": "หัวเชื้อใบเตย", "vi": "Tinh Lá Dứa", "pt": "Ess. Pandan"},
		"ing_essen_tenggiri": {"en": "Mackerel Ess.", "th": "หัวเชื้อปลาอินทรี", "vi": "Tinh Cá Thu", "pt": "Ess. Cavala"},
		"ing_attractant_raja": {"en": "King Pheromone", "th": "ฟีโรโมนราชันย์", "vi": "Dụ Cá Vua", "pt": "Feromônio Rei"},
	}
	if ING_5.has(ing_id):
		var m: Dictionary = ING_5[ing_id]
		if m.has(current_lang):
			return String(m[current_lang])
		return String(m["en"])
	return fallback


func resolve_quick_chat(raw_text: String) -> String:
	if raw_text.begins_with("QC:"):
		var qk := raw_text.trim_prefix("QC:").strip_edges()
		var tr := t(qk)
		if tr != qk:
			return tr
	return raw_text


func translate_hook_location(hook_loc: String, fallback: String = "") -> String:
	var table := {
		"mouth": {
			"id": "Mulut Ikan (SAH)",
			"en": "Fish Mouth (VALID)",
			"th": "ปากปลา (ผ่านเกณฑ์)",
			"vi": "Miệng Cá (HỢP LỆ)",
			"pt": "Boca do Peixe (VÁLIDO)",
		},
		"head": {
			"id": "Luar Kepala (FOUL HOOK)",
			"en": "Outer Head (FOUL HOOK)",
			"th": "นอกหัวปลา (ฟาวล์)",
			"vi": "Ngoài Đầu (PHẠM LUẬT)",
			"pt": "Fora da Cabeça (INVÁLIDO)",
		},
		"body": {
			"id": "Badan Ikan (TIDAK SAH / NYANGKUT)",
			"en": "Fish Body (INVALID / FOUL)",
			"th": "ลำตัวปลา (ฟาวล์ไม่นับคะแนน)",
			"vi": "Thân Cá (KHÔNG HỢP LỆ)",
			"pt": "Corpo do Peixe (INVÁLIDO)",
		},
		"fin": {
			"id": "Sirip Ikan (TIDAK SAH / NYANGKUT)",
			"en": "Fish Fin (INVALID / FOUL)",
			"th": "ครีบปลา (ฟาวล์ไม่นับคะแนน)",
			"vi": "Vây Cá (KHÔNG HỢP LỆ)",
			"pt": "Barbatana (INVÁLIDO)",
		},
		"tail": {
			"id": "Ekor Ikan (TIDAK SAH / NYANGKUT)",
			"en": "Fish Tail (INVALID / FOUL)",
			"th": "หางปลา (ฟาวล์ไม่นับคะแนน)",
			"vi": "Đuôi Cá (KHÔNG HỢP LỆ)",
			"pt": "Cauda (INVÁLIDO)",
		},
		"gill": {
			"id": "Area Insang (FOUL HOOK)",
			"en": "Gill Area (FOUL HOOK)",
			"th": "เหงือกปลา (ฟาวล์)",
			"vi": "Mang Cá (PHẠM LUẬT)",
			"pt": "Guelra (INVÁLIDO)",
		},
	}
	if table.has(hook_loc):
		var m: Dictionary = table[hook_loc]
		if m.has(current_lang):
			return String(m[current_lang])
		return String(m["en"])
	return fallback


func translate_equipment_name(eq_id: String, fallback: String) -> String:
	if current_lang == "id":
		return fallback
	const GEAR_I18N := {
		"rod_bamboo_starter": {"en": "Starter Galatama Rod 180cm", "th": "คันเบ็ดเริ่มต้น 180 ซม.", "vi": "Cần Tập Câu 180cm", "pt": "Vara Inicial 180cm"},
		"rod_fiber_harian": {"en": "Daily Fiber Rod 195cm", "th": "คันไฟเบอร์รายวัน 195 ซม.", "vi": "Cần Sợi Thủy Tinh 195cm", "pt": "Vara Fibra Diária 195cm"},
		"rod_carbon_subang": {"en": "Subang Pro Carbon Rod 210cm", "th": "คันคาร์บอนซูบังโปร 210 ซม.", "vi": "Cần Carbon Subang Pro 210cm", "pt": "Vara Carbono Subang 210cm"},
		"rod_graphite_bogor": {"en": "Bogor Graphite Rod 225cm", "th": "คันกราไฟต์โบกอร์ 225 ซม.", "vi": "Cần Graphite Bogor 225cm", "pt": "Vara Grafite Bogor 225cm"},
		"rod_titan_babon": {"en": "Titan Babon Master Rod 240cm", "th": "คันไททันล่าปลาใหญ่ 240 ซม.", "vi": "Cần Titan Săn Khủng 240cm", "pt": "Vara Titan Babon 240cm"},
		"rod_toray_monster": {"en": "Toray Carbon Monster Rod 255cm", "th": "คันคาร์บอนโทเรย์มอนสเตอร์ 255 ซม.", "vi": "Cần Carbon Toray Quái Vật 255cm", "pt": "Vara Toray Monstro 255cm"},
		"rod_raja_galatama": {"en": "Nusantara King Rod 270cm", "th": "คันราชันย์บ่อตกปลา 270 ซม.", "vi": "Cần Vua Hồ Galatama 270cm", "pt": "Vara Rei Galatama 270cm"},
		"reel_spin_1000": {"en": "Spinning Reel 1000", "th": "รอกสปินนิ่ง 1000", "vi": "Máy Câu Đứng 1000", "pt": "Molinete 1000"},
		"reel_empang_2000": {"en": "Smooth Pond Reel 2000", "th": "รอกบ่อสมูท 2000", "vi": "Máy Câu Hồ Mượt 2000", "pt": "Molinete Lago 2000"},
		"reel_baitcast_3000": {"en": "Galatama Precision Reel 3000", "th": "รอกพรีซิชั่น 3000", "vi": "Máy Câu Chính Xác 3000", "pt": "Molinete Precisão 3000"},
		"reel_dragmaster_4000": {"en": "DragMaster Carbon Reel 4000", "th": "รอกเบรกคาร์บอน 4000", "vi": "Máy Câu DragMaster 4000", "pt": "Molinete DragMaster 4000"},
		"reel_tournament_5000": {"en": "Tournament Master Reel 5000", "th": "รอกทัวร์นาเมนต์มาสเตอร์ 5000", "vi": "Máy Câu Giải Đấu 5000", "pt": "Molinete Torneio 5000"},
		"reel_monster_6000": {"en": "Monster Drag Pro Reel 6000", "th": "รอกมอนสเตอร์เบรกหนัก 6000", "vi": "Máy Câu Săn Khủng 6000", "pt": "Molinete Monstro 6000"},
		"line_mono_6lb": {"en": "Monofilament Line 6lb", "th": "สายเอ็นโมโน 6 ปอนด์", "vi": "Cước Mono 6lb", "pt": "Linha Mono 6lb"},
		"line_mono_12lb": {"en": "Flex Mono Line 12lb", "th": "สายเอ็นเหนียว 12 ปอนด์", "vi": "Cước Mono Dẻo 12lb", "pt": "Linha Mono 12lb"},
		"line_pe2_braid": {"en": "PE 2.0 Braided Line", "th": "สาย PE ถัก 2.0", "vi": "Dây Dù PE 2.0", "pt": "Linha Multifilamento PE 2.0"},
		"line_neklin_bawal": {"en": "Neklin Anti-Pacu Wire Leader 14.5kg", "th": "ช็อคลีดลวดเนคลินกันฟันคม 14.5 กก.", "vi": "Thẻo Cáp Neklin Chống Cắn 14.5kg", "pt": "Encastoador Aço Neklin 14.5kg"},
		"line_fluorocarbon_pro": {"en": "Babon Fluorocarbon Line 30lb", "th": "สายฟลูออโรคาร์บอน 30 ปอนด์", "vi": "Dây Fluorocarbon 30lb", "pt": "Linha Fluorocarbono 30lb"},
		"line_pe5_monster": {"en": "PE 5.0 Monster Braid 50lb", "th": "สาย PE ถัก 5.0 มอนสเตอร์ 50 ปอนด์", "vi": "Dây Dù PE 5.0 Quái Vật 50lb", "pt": "Linha PE 5.0 Monstro 50lb"},
		"hook_carbon_s6": {"en": "Barbless Single Hook #6 (Valid)", "th": "เบ็ดไร้เงี่ยง #6 (ถูกกติกา)", "vi": "Lưỡi Không Ngạnh #6 (Hợp Lệ)", "pt": "Anzol Sem Farpa #6 (Válido)"},
		"hook_carbon_s4": {"en": "Daily Barbless Hook #4", "th": "เบ็ดไร้เงี่ยง #4", "vi": "Lưỡi Không Ngạnh #4", "pt": "Anzol Sem Farpa #4"},
		"hook_owner_babon": {"en": "Trophy Barbless Steel Hook #2", "th": "เบ็ดเหล็กกล้าไร้เงี่ยง #2", "vi": "Lưỡi Thép Không Ngạnh #2", "pt": "Anzol Aço Babon #2"},
		"hook_monster_s1": {"en": "Forged Monster Barbless Hook #1", "th": "เบ็ดมอนสเตอร์ไร้เงี่ยง #1", "vi": "Lưỡi Rèn Quái Vật #1", "pt": "Anzol Forjado Monstro #1"},
		"hook_rangkaian_ganda": {"en": "Double Hook Rig #4 (Casual)", "th": "ชุดเบ็ดคู่ #4 (บ่อชิลล์)", "vi": "Bộ Lưỡi Đôi #4 (Thư Giãn)", "pt": "Chicote Duplo #4"},
		"hook_garong_barbed": {"en": "Treble Barbed Hook #1 (Illegal)", "th": "เบ็ดสามทางมีเงี่ยง #1 (ผิดกติกา)", "vi": "Lưỡi Ba Chấu Có Ngạnh (Cấm)", "pt": "Garatéia #1 (Proibido)"},
		"skin_angler_jacket_blue": {"en": "Classic Blue Angler Jacket", "th": "เสื้อแจ็คเก็ตตกปลาสีน้ำเงิน", "vi": "Áo Khoác Cần Thủ Xanh", "pt": "Jaqueta Azul Clássica"},
		"skin_angler_batik_gold": {"en": "Champion Gold Batik Vest", "th": "เสื้อบาติกทองแชมป์เปี้ยน", "vi": "Áo Batik Vàng Nhà Vô Địch", "pt": "Colete Batik Dourado"},
		"skin_jersey_merah_putih": {"en": "Garuda Red-White Pro Jersey", "th": "เสื้อแข่งการูด้าแดงขาว", "vi": "Áo Đấu Garuda Đỏ Trắng", "pt": "Camisa Pro Vermelha e Branca"},
		"skin_hoodie_malam_neon": {"en": "Night Neon Galatama Hoodie", "th": "ฮู้ดดี้ตกปลากลางคืนนีออน", "vi": "Áo Hoodie Câu Đêm Neon", "pt": "Moletom Noturno Neon"},
		"skin_kemeja_jawara_sunda": {"en": "Sundanese Champion Pangsi Shirt", "th": "เสื้อจอมยุทธ์ซุนดา", "vi": "Áo Pangsi Cao Thủ Sunda", "pt": "Camisa Campeão Sunda"},
		"hat_cap_galatama": {"en": "Classic Galatama Cap", "th": "หมวกแก๊ป Galatama คลาสสิก", "vi": "Mũ Lưỡi Trai Galatama", "pt": "Boné Clássico Galatama"},
		"hat_caping_sunda": {"en": "Traditional Bamboo Hat", "th": "งอบไม้ไผ่พื้นเมือง", "vi": "Nón Tre Truyền Thống", "pt": "Chapéu de Bambu"},
		"hat_bucket_empang": {"en": "Sun-Shield Pond Bucket Hat", "th": "หมวกบักเก็ตกันแดดขอบบ่อ", "vi": "Mũ Tai Bèo Chống Nắng", "pt": "Chapéu Bucket de Pesca"},
		"hat_kacamata_pro": {"en": "Pro Cap & Polarized Shades", "th": "หมวกพร้อมแว่นตัดแสงโปร", "vi": "Mũ & Kính Phân Cực Pro", "pt": "Boné + Óculos Polarizado"},
		"hat_peci_jawara": {"en": "Velvet Champion Peci", "th": "หมวกเปซีดำจอมยุทธ์", "vi": "Mũ Peci Cao Thủ", "pt": "Peci Preto Campeão"},
		"cosmetic_starlight_cyan": {"en": "Neon Cyan Float Starlight", "th": "แท่งเรืองแสงทุ่นสีฟ้าไซอัน", "vi": "Đèn Phao Đêm Cyan Neon", "pt": "Starlight Boia Ciano Neon"},
		"cosmetic_starlight_gold": {"en": "Champion Gold Float Starlight", "th": "แท่งเรืองแสงทุ่นสีทองแชมป์", "vi": "Đèn Phao Đêm Vàng Vô Địch", "pt": "Starlight Boia Ouro Campeão"},
	}
	if GEAR_I18N.has(eq_id):
		var m: Dictionary = GEAR_I18N[eq_id]
		if m.has(current_lang):
			return String(m[current_lang])
		return String(m["en"])
	return fallback


func translate_species_name(species_id_or_raw: String) -> String:
	var low := species_id_or_raw.to_lower()
	if "arapaima" in low:
		return t("sp_arapaima")
	if "gurame" in low or "gourami" in low:
		return t("sp_gurame")
	if "nila" in low or "tilapia" in low:
		return t("sp_nila_merah")
	if "lele" in low or "catfish" in low:
		return t("sp_lele_master")
	if "patin" in low or "jambal" in low or "pangasius" in low:
		return t("sp_patin")
	if "bawal" in low or "pacu" in low:
		return t("sp_bawal")
	if "babon" in low or "indukan" in low:
		return t("sp_ikan_mas_babon")
	if "ikan_mas" in low or "ikan mas" in low or "carp" in low:
		return t("sp_ikan_mas")
	return species_id_or_raw


func translate_pond_name(pond_id: String, fallback: String = "") -> String:
	var key := "pond_name_" + pond_id
	var translated := t(key)
	if translated != key:
		return translated
	return fallback if not fallback.is_empty() else pond_id


func translate_pond_rules_summary(r: Dictionary) -> String:
	var vname := String(r.get("venue_name", "Galatama Pond"))
	var max_h: int = int(r.get("max_hooks_per_rig", 1))
	var max_t: float = float(r.get("max_line_tension_kg", 16.0))
	var babon_kg: float = float(r.get("babon_threshold_kg", 5.5))
	var jp_kg: float = float(r.get("jackpot_threshold_kg", 8.2))
	var jp_gold: int = int(r.get("jackpot_bonus_gold", 350))
	var allow_chum: bool = bool(r.get("allow_chumming_boman", true))
	var max_chum: int = int(r.get("max_chum_per_session", 3))
	var banned: Array = r.get("prohibited_ingredients", [])
	var banned_names: PackedStringArray = []
	for b in banned:
		var bid := String(b)
		banned_names.append(translate_ingredient_name(bid, bid.replace("ing_", "").replace("_", " ").capitalize()))
	var banned_txt := ", ".join(banned_names)

	match current_lang:
		"th":
			var b_th := ("\n• ห้ามใช้ส่วนผสม: %s" % banned_txt) if not banned.is_empty() else ""
			var c_th := ("อนุญาตอ่อยเหยื่อสูงสุด %d ครั้ง" % max_chum) if allow_chum else "ห้ามอ่อยเหยื่อ (Boman)"
			return "บ่อ: %s\nเบ็ดสูงสุด: %d ตะขอ | สายสูงสุด: %.1f กก.\nปลาใหญ่: >= %.1f กก. | แจ็คพอต: >= %.1f กก. (+%dG)\n\n• ใช้ 1 คันเบ็ดไร้เงี่ยง • %s%s\n• นับคะแนนเฉพาะปลาที่เกี่ยวปากเท่านั้น (ฟาวล์ = 0 คะแนน)\n• ชั่งน้ำหนักดิจิทัลแล้วปล่อยคืนบ่อ (Catch & Release)" % [vname, max_h, max_t, babon_kg, jp_kg, jp_gold, c_th, b_th]
		"vi":
			var b_vi := ("\n• Nguyên liệu cấm: %s" % banned_txt) if not banned.is_empty() else ""
			var c_vi := ("Được xả mồi tối đa %d lần" % max_chum) if allow_chum else "Cấm xả mồi (Boman)"
			return "Hồ: %s\nTối đa: %d lưỡi | Dây tối đa: %.1f kg\nCá Khủng: >= %.1f kg | Jackpot: >= %.1f kg (+%dG)\n\n• 1 cần câu lưỡi không ngạnh • %s%s\n• BẮT BUỘC ĐÓNG MIỆNG — Cá dính thân/đuôi/vây = 0 điểm\n• Cân điện tử trọng tài & Thả cá sống (Catch & Release)" % [vname, max_h, max_t, babon_kg, jp_kg, jp_gold, c_vi, b_vi]
		"pt":
			var b_pt := ("\n• Ingredientes proibidos: %s" % banned_txt) if not banned.is_empty() else ""
			var c_pt := ("Ceva liberada (máx %dx)" % max_chum) if allow_chum else "Proibido cevar (Boman)"
			return "Pesqueiro: %s\nMáx Anzóis: %d | Linha Máx: %.1f kg\nBabon: >= %.1f kg | Jackpot: >= %.1f kg (+%dG)\n\n• 1 vara ativa e anzol sem farpa • %s%s\n• OBRIGATÓRIO FISGAR PELA BOCA — Corpo/cauda = 0 pontos\n• Pesagem oficial e Pesque e Solte obrigatório" % [vname, max_h, max_t, babon_kg, jp_kg, jp_gold, c_pt, b_pt]
		"en":
			var b_en := ("\n• Prohibited bait: %s" % banned_txt) if not banned.is_empty() else ""
			var c_en := ("Chumming allowed (max %dx)" % max_chum) if allow_chum else "Chumming forbidden (VIP rule)"
			return "Venue: %s\nMax Hooks: %d | Max Line: %.1f kg\nTrophy Babon: >= %.1f kg | Jackpot: >= %.1f kg (+%dG)\n\n• 1 active rod & barbless hook • %s%s\n• MANDATORY MOUTH-HOOKED — Body/tail/fin foul-hooks = 0 pts\n• Official Digital Scale & Mandatory Catch & Release" % [vname, max_h, max_t, babon_kg, jp_kg, jp_gold, c_en, b_en]
		_:
			return ""


func translate_server_error(code: String, fallback: String, args: Array = []) -> String:
	var key := "srv_" + code.to_lower()
	var tr := t(key, args)
	if tr != key:
		return tr
	return fallback


func translate_rule_violation(verdict: Dictionary) -> String:
	var fallback := String(verdict.get("message", "Rule Violation"))
	var mcode := String(verdict.get("message_code", ""))
	var raw_args: Array = verdict.get("message_args", []) if typeof(verdict.get("message_args")) == TYPE_ARRAY else []
	var fmt_args: Array = []
	for a in raw_args:
		var sa := String(a)
		if mcode == "srv_viol_foul_hook":
			fmt_args.append(translate_hook_location(sa, sa))
		else:
			fmt_args.append(sa)
	if not mcode.is_empty():
		var tr := t(mcode, fmt_args)
		if tr != mcode:
			if bool(verdict.get("disqualified", false)) and mcode != "srv_viol_disqualified":
				return tr + " " + t("srv_viol_dq_suffix")
			return tr
	var vtype := String(verdict.get("violation", ""))
	if not vtype.is_empty():
		var vkey := "srv_viol_" + vtype
		var vtr := t(vkey, fmt_args)
		if vtr != vkey:
			if bool(verdict.get("disqualified", false)):
				return vtr + " " + t("srv_viol_dq_suffix")
			return vtr
	return fallback
