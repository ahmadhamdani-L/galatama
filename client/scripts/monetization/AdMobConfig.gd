extends RefCounted
class_name AdMobConfig
## Centralized Google AdMob Android IDs & Pacing Policy for Galatama Indonesia Online.
## Automatically uses Google's official TEST Ad Unit IDs in debug builds so your AdMob
## account stays 100% safe from accidental invalid-traffic strikes during local testing,
## and switches to your live production Ad Unit IDs in release builds.

const ANDROID_APP_ID := "ca-app-pub-6953774620667597~4513378778"

## Default Production Rewarded Video Unit ID (used by all 5 placements unless overridden below)
const ANDROID_REWARDED_UNIT_ID := "ca-app-pub-6953774620667597/8029475623"

## Dedicated per-placement Production Rewarded Video Unit IDs (granular eCPM reporting in AdMob Console)
const PLACEMENT_REWARDED_UNIT_IDS := {
	"ticket_progress": "ca-app-pub-6953774620667597/8029475623",
	"double_catch_gold": "ca-app-pub-6953774620667597/1063083340",
	"free_rod_repair": "ca-app-pub-6953774620667597/8404039826",
	"double_daily_reward": "ca-app-pub-6953774620667597/2522614023",
	"emergency_bait_pack": "ca-app-pub-6953774620667597/6270287343",
}

## Production Polite Post-Round Interstitial Unit ID (Galatama_Interstitial_PostPodium)
const ANDROID_INTERSTITIAL_UNIT_ID := "ca-app-pub-6953774620667597/2376165015"

## Official Google AdMob Test Ad Unit IDs (always safe to click in debug/emulator builds)
const ANDROID_TEST_REWARDED_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"
const ANDROID_TEST_INTERSTITIAL_UNIT_ID := "ca-app-pub-3940256099942544/1033173712"

## Default custom_data keys matched by backend /api/v1/ads/admob/ssv
const REWARDED_CUSTOM_DATA := "ticket_progress"
const PLACEMENT_TICKET := "ticket_progress"
const PLACEMENT_DOUBLE_CATCH := "double_catch_gold"
const PLACEMENT_FREE_REPAIR := "free_rod_repair"
const PLACEMENT_DOUBLE_DAILY := "double_daily_reward"
const PLACEMENT_EMERGENCY_BAIT := "emergency_bait_pack"

## Polite Interstitial Pacing (keeps Day-1 retention high & rewards VIP subscribers)
const INTERSTITIAL_COOLDOWN_SEC := 360.0 # Minimum 6 minutes between interstitials
const INTERSTITIAL_MIN_SESSIONS := 3     # Never show interstitials during a new player's first 2 sessions


static func get_app_id() -> String:
	return ANDROID_APP_ID


static func get_active_rewarded_unit_id(force_production: bool = false, placement: String = "ticket_progress") -> String:
	if force_production or not OS.is_debug_build():
		var override_id := String(PLACEMENT_REWARDED_UNIT_IDS.get(placement, "")).strip_edges()
		if not override_id.is_empty():
			return override_id
		return ANDROID_REWARDED_UNIT_ID
	return ANDROID_TEST_REWARDED_UNIT_ID


static func get_active_interstitial_unit_id(force_production: bool = false) -> String:
	if force_production or not OS.is_debug_build():
		return ANDROID_INTERSTITIAL_UNIT_ID.strip_edges()
	return ANDROID_TEST_INTERSTITIAL_UNIT_ID


static func is_interstitial_configured(force_production: bool = false) -> bool:
	return not get_active_interstitial_unit_id(force_production).is_empty()
