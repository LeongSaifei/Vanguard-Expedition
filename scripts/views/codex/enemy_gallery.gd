extends "res://scripts/views/shared/characters/character_browser.gd"

const Catalog = preload("res://scripts/contracts/game_catalog_view.gd")
const Facts = preload("res://scripts/views/codex/codex_fact_table.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")
## Read-only character codex. New artwork never assigns combat rules or roster jobs.
const Bindings = preload("res://scripts/views/shared/widgets/scene_bindings.gd")
const Library = preload("res://scripts/views/shared/characters/character_library.gd")
var library := Library.new(true)
var story: Label
var detail_facts: Facts
var entry_number: Label
var signature_play: Button
var almanac: Dictionary = GameCatalogView.character_profiles()
var selected := ""
var enemy_details: Dictionary = {}
var human_tab: Button
var monster_tab: Button
var category := "Monsters"
var _last_selection: Dictionary = {}

func _ready() -> void:
	super._ready()
	character_selected.connect(select)
	selection_requested.connect(select)
	reset_requested.connect(func(): set_category(category))
	var nodes := Bindings.collect(self, "gallery_ref")
	for key in nodes:
		if key != "grid":
			set(key, nodes[key])
	detail_facts = Facts.new()
	var content := story.get_parent()
	content.add_child(detail_facts)
	content.move_child(detail_facts, signature_play.get_index())
	Facts.style_story(story)
	signature_play.pressed.connect(_demonstrate_signature)
	filter.item_selected.connect(_filter)
	search.text_changed.connect(func(_text): _filter(filter.selected))
	for entry in [["Humans", human_tab], ["Monsters", monster_tab]]:
		UI.set_copy(entry[1], Library.CATEGORIES[entry[0]])
		entry[1].pressed.connect(set_category.bind(entry[0]))
	for group in Library.CATEGORIES:
		for role in library.roles(group):
			add_character(library, str(role.id))
	set_category(category)

func set_category(value: String) -> void:
	if not Library.CATEGORIES.has(value):
		return
	if not selected.is_empty():
		_last_selection[category] = selected
	category = value
	for entry in [["Humans", human_tab], ["Monsters", monster_tab]]:
		entry[1].set_pressed_no_signal(entry[0] == category)
	search.text = ""
	filter.clear()
	filter.add_item(GameText.codex_ui("achievement_page.ready") + str(Library.CATEGORIES[category]))
	filter.set_item_metadata(0, "")
	var groups: Array = []
	for role in library.roles(category):
		var group: String = GameCatalogView.character_group_id(role.id)
		if not groups.has(group):
			groups.append(group)
	for group in groups:
		filter.add_item(GameCatalogView.character_group_label(group))
		filter.set_item_metadata(filter.item_count - 1, group)
	filter.select(0)
	selected = str(_last_selection.get(category, ""))
	_filter(0)

func _filter(index: int) -> void:
	var first := ""
	var visible_count := 0
	var query := search.text.strip_edges().to_lower()
	var group := str(filter.get_item_metadata(index)) if index >= 0 else ""
	for id in cards:
		var card = cards[id]
		var matches: bool = id.begins_with(category + "/") and (group.is_empty() or GameCatalogView.character_group_id(id) == group)
		matches = matches and (query.is_empty() or (library.title(id) + " " + str(id) + " " + library.group_title(id)).to_lower().contains(query))
		card.visible = matches
		if matches:
			visible_count += 1
			index_view.prepare_card(library, id, true)
			if first.is_empty():
				first = id
	UI.set_copy(count, "%d / %d" % [visible_count, library.roles(category).size()])
	empty.visible = first.is_empty()
	set_has_results(not first.is_empty())
	info_panel.visible = not first.is_empty()
	# Empty results hide the dossier, but must not discard the entry being read.
	if not first.is_empty() and (not cards.has(selected) or not cards[selected].visible):
		selected = first
	if not first.is_empty():
		select(selected)
	else:
		preview.set_motion_enabled(false)

func select(id: String) -> void:
	if not cards.has(id) or not cards[id].visible:
		return
	var changed := current_selection != id
	selected = id
	_last_selection[category] = id
	UI.set_copy(title, library.title(id))
	UI.set_copy(subtitle, CopyFormat.meta(library.group_title(id), library.entries[id].name))
	show_character(library, id, true)
	# A matching search must preserve the chosen action and reading position.
	# Empty results pause the preview, so restore the user's playback preference.
	portrait_view.sync_motion()
	if changed:
		_refresh_details()
		journal_scroll.scroll_vertical = 0
	_update_page_number()

## Optional authored gameplay descriptions; no stats are invented from artwork.
func set_enemy_details(values: Dictionary) -> void:
	enemy_details = values.duplicate(true)
	if is_node_ready():
		_refresh_details()

func _refresh_details() -> void:
	var data: Dictionary = enemy_details.get(selected, {})
	var profile: Dictionary = almanac.get(selected, {})
	UI.set_copy(story, str(profile.get("story", "")))
	role_badge.hide()
	var signature_index := _signature_index()
	signature_play.disabled = signature_index < 0
	UI.set_copy(signature_play, GameText.codex_ui("enemy_gallery.refresh_details.signature_play_text"))
	if signature_index < 0:
		UI.set_copy(signature_play, GameText.codex_ui("enemy_gallery.refresh_details.signature_play_text_2"))

	var position := library.roles(category).find(library.entries.get(selected, {})) + 1
	UI.set_copy(entry_number, GameText.codex_ui("enemy_gallery.refresh_details.entry_number_text") % [Library.CATEGORIES[category], position])
	var attributes: Dictionary = data.get("attributes", {})
	if attributes.is_empty() and library.entries.has(selected):
		attributes = {
			GameText.codex_ui("enemy_gallery.attribute.category"): Library.CATEGORIES[category],
			GameText.codex_ui("enemy_gallery.attribute.lineage"): library.group_title(selected),
			GameText.codex_ui("enemy_gallery.attribute.moves"): GameText.codex_ui("enemy_gallery.refresh_details") % library.entries[selected].animations.size(),
		}
	var facts: Array = []
	for key in attributes:
		facts.append(["attr_%d" % facts.size(), str(key), str(attributes[key])])
	var combat := Catalog.codex_monster_attributes(selected)
	facts.append_array(Facts.monster_facts(profile, combat))
	var move_name := String(profile.get("skill_name", ""))
	if not move_name.is_empty():
		facts.append(["move", GameText.codex_ui("fact.move"), move_name])
	var notes: Array = []
	if profile.has("effect") and profile.has("counter"):
		notes.append(["effect", GameText.codex_ui("fact.effect"), profile.effect])
		notes.append(["counter", GameText.codex_ui("fact.counter"), profile.counter])
	if not String(combat.get("tactic", "")).is_empty():
		notes.append(["race", GameText.codex_ui("fact.race"), combat.tactic])
	if not String(data.get("traits", "")).is_empty():
		notes.append(["traits", GameText.codex_ui("fact.other"), String(data.traits)])
	detail_facts.set_facts(facts, notes)


func _update_page_number() -> void:
	update_page_number(selected)

func _signature_index() -> int:
	var preferred := str(almanac.get(selected, {}).get("action", ""))
	for action in [preferred, "flame_breath", "time_rewind", "frost_cast", "spore_aura", "gravity_net", "rift_open", "tomb_place", "trap_place", "smoke", "cast", "howl", "attack2", "attack1", "attack", "roll_attack", "meow_vfx", "meow", "bark", "transform"]:
		for index in action_picker.item_count:
			if str(action_picker.get_item_metadata(index)) == action:
				return index
	return -1

func _demonstrate_signature() -> void:
	var chosen := _signature_index()
	if chosen < 0:
		return
	paused = false
	action_picker.select(chosen)
	_play_selected()
