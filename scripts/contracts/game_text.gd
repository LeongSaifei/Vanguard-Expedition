@tool
class_name GameText
extends RefCounted
## JSON templates are loaded once as Godot resources. Callers supply runtime arguments.
## Supports zero-overhead default Chinese lookups plus optional TranslationServer locale overlays
## under `res://data/copy/locales/<lang>/<table>.json` with automatic fallback.

const Glossary = preload("res://scripts/contracts/glossary.gd")
const CacheRegistry = preload("res://scripts/services/cache_registry.gd")

static var _locale_override := ""
static var _locale_tables: Dictionary[String, Dictionary] = {}
static var _cache_registered := false


static func _static_init() -> void:
	_ensure_cache_registered()


static func _ensure_cache_registered() -> void:
	if _cache_registered:
		return
	_cache_registered = true
	CacheRegistry.register(clear_cache)


static func clear_cache() -> void:
	_locale_tables.clear()


static func set_locale(locale: String) -> void:
	var normalized := locale.strip_edges()
	if _locale_override != normalized:
		_locale_override = normalized
		_locale_tables.clear()


static func active_locale() -> String:
	if not _locale_override.is_empty():
		return _locale_override
	return TranslationServer.get_locale()


static func _is_default_locale(locale: String) -> bool:
	return locale.is_empty() or locale.begins_with("zh")


static func _overlay_table(locale: String, table_name: String) -> Dictionary:
	var cache_key := "%s:%s" % [locale, table_name]
	if _locale_tables.has(cache_key):
		return _locale_tables[cache_key]
	var lang := locale.get_slice("_", 0).get_slice("-", 0).to_lower()
	var loaded := {}
	for candidate in [
		"res://data/copy/locales/%s/%s.json" % [locale, table_name],
		"res://data/copy/locales/%s/%s.json" % [lang, table_name],
	]:
		if ResourceLoader.exists(candidate):
			var res: Variant = ResourceLoader.load(candidate)
			if res is JSON and res.data is Dictionary:
				loaded = res.data
				break
	_locale_tables[cache_key] = loaded
	return loaded


static func _lookup(table_name: String, default_data: Dictionary, key: String, keep_icons := false) -> String:
	var loc := active_locale()
	if not _is_default_locale(loc):
		var overlay := _overlay_table(loc, table_name)
		if overlay.has(key):
			return Glossary.resolve_copy(String(overlay[key]), keep_icons)
		var tr_key := "%s.%s" % [table_name, key]
		var translated := TranslationServer.translate(StringName(tr_key))
		if String(translated) != tr_key and not String(translated).is_empty():
			return Glossary.resolve_copy(String(translated), keep_icons)
	return Glossary.resolve_copy(default_data[key], keep_icons)


static func battle_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/battle_ui.json")
	return _lookup("battle_ui", TEXT.data, key, keep_icons)


static func camp_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/camp_ui.json")
	return _lookup("camp_ui", TEXT.data, key, keep_icons)


static func codex_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/codex_ui.json")
	return _lookup("codex_ui", TEXT.data, key, keep_icons)


static func forge_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/forge_ui.json")
	return _lookup("forge_ui", TEXT.data, key, keep_icons)


static func interface(key: String) -> String:
	const TEXT = preload("res://data/copy/interface.json")
	return _lookup("interface", TEXT.data, key)


static func npc_dialogue(key: String, fields: Dictionary = {}) -> String:
	const TEXT = preload("res://data/copy/npc_dialogue.json")
	var template := _lookup("npc_dialogue", TEXT.data, key)
	return template if fields.is_empty() else template.format(fields)


static func npc_interactions(key: String, fields: Dictionary = {}) -> String:
	const TEXT = preload("res://data/copy/npc_interactions.json")
	var template := _lookup("npc_interactions", TEXT.data, key)
	return template if fields.is_empty() else template.format(fields)


static func residence_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/residence_ui.json")
	return _lookup("residence_ui", TEXT.data, key, keep_icons)


static func settings_ui(key: String) -> String:
	const TEXT = preload("res://data/copy/settings_ui.json")
	return _lookup("settings_ui", TEXT.data, key)


static func shop_bag_ui(key: String, keep_icons := false) -> String:
	const TEXT = preload("res://data/copy/shop_bag_ui.json")
	return _lookup("shop_bag_ui", TEXT.data, key, keep_icons)


static func almanac_ui(key: String) -> String:
	const TEXT = preload("res://data/copy/almanac_ui.json")
	return _lookup("almanac_ui", TEXT.data, key)



static func gear_workshop(key: String) -> String:
	const TEXT = preload("res://data/copy/gear_workshop.json")
	return _lookup("gear_workshop", TEXT.data, key)


static func career_tree(key: String) -> String:
	const TEXT = preload("res://data/copy/career_tree.json")
	return _lookup("career_tree", TEXT.data, key)


static func stage_drop(key: String) -> String:
	var entry := "drop." + key
	return five_class(entry)


static func five_class(key: String) -> String:
	const TEXT = preload("res://data/copy/five_class.json")
	return _lookup("five_class", TEXT.data, key)
