extends RefCounted
## Display, audio, and camp environment preferences persisted separately from game progression.
## Stored in INI format under `user://interface_settings.cfg` (`[display]` section).

const SECTION := "display"
const DISPLAY_KEYS: Array[String] = [
	"pinned",
	"dock_pinned",
	"start_compact",
	"seasonal_mode",
	"confirm_aptitude_reroll",
	"villager_bubbles_enabled",
	"reduce_motion",
	"daylight_mode",
	"thunder_enabled",
	"precipitation_enabled",
	"seasonal_particles_enabled",
	"festival_decor_enabled",
	"ambient_audio_enabled",
	"climate_chronicle",
	"codex_favorites",
	"dock_scale",
	"fps_cap",
	"master_volume",
	"ui_volume",
	"sfx_volume",
	"ambient_volume",
	"bgm_volume",
	"battle_audio_enabled",
	"ui_sfx_enabled",
	"dock",
	"camp_clock_offset",
	"camp_environment",
]
const DEFAULTS := {
	"pinned": false,
	"dock_pinned": true,
	"start_compact": false,
	"seasonal_mode": 0,
	"confirm_aptitude_reroll": true,
	"villager_bubbles_enabled": true,
	"reduce_motion": false,
	"daylight_mode": "cycle",
	"thunder_enabled": true,
	"precipitation_enabled": true,
	"seasonal_particles_enabled": true,
	"festival_decor_enabled": true,
	"ambient_audio_enabled": true,
	"dock_scale": 0.0,
	"fps_cap": 60,
	"master_volume": 100,
	"ui_volume": 100,
	"sfx_volume": 100,
	"ambient_volume": 100,
	"bgm_volume": 100,
	"battle_audio_enabled": true,
	"ui_sfx_enabled": true,
	"camp_clock_offset": 0.0,
}

var path: String


func _init(value := "user://interface_settings.cfg") -> void:
	path = value


## Returns true when the OS requests reduced animation (non-headless only).
static func os_prefers_reduced_motion() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return DisplayServer.accessibility_should_reduce_animation()


## Returns a copy of default scalar display/audio preference values.
static func defaults() -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	if os_prefers_reduced_motion():
		out["reduce_motion"] = true
	return out


## Reads whitelisted keys from the `[display]` section; returns `{}` when missing or unreadable.
func read() -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return {}
	var values := {}
	for key in DISPLAY_KEYS:
		if config.has_section_key(SECTION, key):
			values[key] = config.get_value(SECTION, key)
	return values


## Keep only an installation flag, never an identity, password or session token.
func account_initialized() -> bool:
	var config := ConfigFile.new()
	return config.load(path) == OK and config.get_value("account", "initialized", false) == true


func mark_account_initialized() -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		var result := config.load(path)
		if result != OK:
			return result
	config.set_value("account", "initialized", true)
	return config.save(path)


## Writes whitelisted keys in `values` to the `[display]` section.
func write(values: Dictionary) -> Error:
	var config := ConfigFile.new()
	if account_initialized():
		config.set_value("account", "initialized", true)
	for key in DISPLAY_KEYS:
		if values.has(key):
			config.set_value(SECTION, key, values[key])
	return config.save(path)
