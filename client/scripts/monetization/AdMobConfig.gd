extends RefCounted
class_name AdMobConfig
## Centralized Google AdMob Android IDs for Galatama Indonesia Online.
## Automatically uses Google's official test Rewarded Video unit ID in debug builds
## to prevent accidental invalid-traffic policy strikes during local development,
## and switches to the live production unit ID in release builds.

const ANDROID_APP_ID := "ca-app-pub-6953774620667597~4513378778"
const ANDROID_REWARDED_UNIT_ID := "ca-app-pub-6953774620667597/8029475623"
const ANDROID_TEST_REWARDED_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"
const REWARDED_CUSTOM_DATA := "ticket_progress"


static func get_app_id() -> String:
	return ANDROID_APP_ID


static func get_active_rewarded_unit_id(force_production: bool = false) -> String:
	if force_production or not OS.is_debug_build():
		return ANDROID_REWARDED_UNIT_ID
	return ANDROID_TEST_REWARDED_UNIT_ID
