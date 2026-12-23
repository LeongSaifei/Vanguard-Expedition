extends RefCounted
## Render persistent candidates and confirm an exact dismissal quote.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")


static func render(panel: CanvasLayer, parent: Control) -> void:
	var t: Dictionary = panel.state.tavern
	panel._text(parent, GameText.five_class("tavern.first_team")).name = "TavernTeamGuide"
	if panel.state.get("squad_gift_available", false):
		panel._text(parent, GameText.five_class("tavern.squad_gift"))
		var rewards: Control = panel._row(parent)
		for job: String in ["knight", "rogue", "mage", "ranger", "cleric"]:
			var button: Button = panel._act(rewards, panel.catalog.roles[job].name, "five_squad_gift", job)
			button.name = "SquadGift_" + job
	var queued: int = panel.state.five_class.get("waiting_recruits", []).size()
	if queued > 0: panel._text(parent, GameText.five_class("tavern.waiting") % queued)
	var top: Control = panel._row(parent)
	panel._button(top,GameText.five_class("drop.open"),panel._open_facility.bind("stock")).name = "TavernDrops"
	panel._button(top,GameText.five_class("drop.travel"),panel._travel_to_expedition).name = "TavernExpedition"
	panel._text(top,GameText.five_class("tavern.stock") % t.free)
	panel._act(top,GameText.five_class("tavern.refresh"),"five_tavern_refresh",str(t.serial))
	if t.offers.is_empty(): panel._text(parent,GameText.five_class("tavern.empty"))
	for id: String in t.offers:
		var item: Dictionary = t.offers[id]
		var row: Control = panel._row(parent)
		var visual: String = panel.model.class_visual(item.origin)
		var portrait := TextureRect.new()
		portrait.name = "TavernPortrait_"+id
		portrait.texture = Dossier.character_texture(panel.host.character_library,visual)
		portrait.custom_minimum_size = Vector2(48,48)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(portrait)
		var job: String = panel.host.character_library.group_title(visual)
		var tier := GameText.five_class(panel.APT_TIER_KEYS[item.quality])
		var identity: Label = panel._text(row,CopyFormat.meta(panel.model.class_label(item.origin),CopyFormat.meta(job,tier)))
		identity.autowrap_mode = TextServer.AUTOWRAP_OFF
		identity.custom_minimum_size.x = 172
		panel._text(row,GameText.five_class("tavern.stats") % [item.aptitude.hp,item.aptitude.atk,item.aptitude.def]).autowrap_mode = TextServer.AUTOWRAP_OFF
		panel._act(row,GameText.five_class("tavern.unlock" if item.locked else "tavern.lock"),"five_tavern_lock",id)
		panel._act(row,GameText.five_class("nav.buy"),"five_hire",id)
	panel._text(parent,GameText.five_class("tavern.manage"))
	var ids := _filter(panel,parent)
	if ids.is_empty():
		panel._text(parent,GameText.five_class("tavern.none"))
		return
	_preview(panel,parent,"batch:"+",".join(ids))
	for uid: String in ids:
		var d: Dictionary = panel.state.five_class.members[uid]
		var line: Control = panel._row(parent)
		var apt: Dictionary = d.aptitude
		var info := GameText.five_class("tavern.stats") % [apt.hp,apt.atk,apt.def]
		var role: String = panel.catalog.roles[panel.state.roster[uid].archetype].name
		panel._text(line,CopyFormat.join_meta([panel._member_caption(uid),role,GameText.five_class(panel.APT_TIER_KEYS[d.quality]),info])).autowrap_mode = TextServer.AUTOWRAP_OFF
		panel._act(line,GameText.five_class("tavern.unlock" if d.get("locked",false) else "tavern.lock"),"five_mark",uid+"@locked")
		panel._act(line,GameText.five_class("tavern.unkeep" if d.get("favorite",false) else "tavern.keep"),"five_mark",uid+"@favorite")
		_preview(panel,line,uid)


static func _toggle(panel: CanvasLayer, value: String) -> void:
	panel.tavern_confirm = value
	panel._dirty()


static func _preview(panel: CanvasLayer, parent: Control, target: String) -> void:
	var title := GameText.five_class("tavern.batch" if target.begins_with("batch:") else "tavern.preview")
	var preview: Button = panel._button(parent,title,_toggle.bind(panel,target))
	preview.name = "DismissBatch" if target.begins_with("batch:") else "Dismiss_" + target
	if panel.tavern_confirm != target: return
	var q: Dictionary = panel.model.availability("five_dismiss",target)
	if not q.ok:
		panel._text(parent,q.reason)
	else:
		var names: Array[String] = []
		for uid: String in q.ids: names.append(panel._member_caption(uid))
		panel._text(parent,CopyFormat.join_meta(names))
		var stones: Array[String] = []
		for key: String in q.refund.stones:
			stones.append("%s %d" % [GameText.stage_drop(key),q.refund.stones[key]])
		var amount := "0" if stones.is_empty() else CopyFormat.join_meta(stones)
		panel._text(parent,GameText.five_class("tavern.refund") % [q.refund.gear,q.refund.books,q.refund.gold,amount])
		panel._button(parent,GameText.five_class("tavern.confirm") % q.ids.size(),_submit.bind(panel,q.confirm,title))
	panel._button(parent,GameText.five_class("tavern.cancel"),_toggle.bind(panel,""))


static func _submit(panel: CanvasLayer, token: String, title: String) -> void:
	panel.tavern_confirm = ""
	panel._use("five_dismiss",token,title)


static func _change(value: String, panel: CanvasLayer, field: String) -> void:
	var filters: Dictionary = panel.get_meta("tavern_filters",{})
	filters[field] = value.strip_edges()
	panel.set_meta("tavern_filters",filters)
	_toggle(panel,"")


static func _picker(panel: CanvasLayer, row: Control, field: String, labels: Dictionary, filters: Dictionary) -> void:
	var picker := OptionButton.new()
	row.add_child(picker)
	var keys := labels.keys()
	for key: String in keys: picker.add_item(labels[key])
	picker.select(maxi(0,keys.find(filters.get(field,""))))
	picker.item_selected.connect(func(i: int) -> void: _change(keys[i],panel,field))


static func _reset(panel: CanvasLayer) -> void:
	panel.set_meta("tavern_draft","")
	panel.set_meta("tavern_filters",{})
	_toggle(panel,"")


static func _filter(panel: CanvasLayer, parent: Control) -> Array[String]:
	var row: Control = panel._row(parent)
	var filters: Dictionary = panel.get_meta("tavern_filters",{})
	var search := LineEdit.new()
	search.name = "TavernSearch"
	row.add_child(search)
	search.placeholder_text = GameText.five_class("tavern.search")
	UI.set_copy(search, panel.get_meta("tavern_draft",filters.get("name","")))
	search.custom_minimum_size.x = 215
	search.text_changed.connect(func(value: String) -> void: panel.set_meta("tavern_draft",value))
	search.text_submitted.connect(func(value: String) -> void:
		search.release_focus()
		_change(value,panel,"name")
	)
	var jobs := {"":GameText.five_class("tavern.all")}
	for key: String in panel.catalog.roles: jobs[key] = panel.catalog.roles[key].name
	_picker(panel,row,"job",jobs,filters)
	var branches := {"":GameText.five_class("tavern.branch")}
	var orders := {}
	for key: String in ["order","job","quality","level","aptitude"]:
		var entry := "tavern." + key
		orders[key] = GameText.five_class(entry)
	var ids: Array[String] = []
	var scores := {}
	var query := str(filters.get("name","")).strip_edges()
	var order: String = filters.get("sort","order")
	for uid: String in panel.state.roster:
		var d: Dictionary = panel.state.five_class.members[uid]
		var branch: String = d.get("branch_id","")
		if branch != "" and not branches.has(branch):
			var career: Dictionary = panel.model.class_career_data(uid)
			branches[branch] = career.get("kit",{}).get("options",{}).get(branch,{}).get("name",jobs[panel.state.roster[uid].archetype])
		var member: Dictionary = panel.state.roster[uid]
		if filters.get("job","") not in ["",member.archetype]: continue
		if filters.get("branch","") not in ["",branch]: continue
		if not query.is_empty() and not String(panel._member_name(uid)).contains(query): continue
		ids.append(uid)
		match order:
			"job": scores[uid] = -jobs.keys().find(member.archetype)
			"quality": scores[uid] = d.quality
			"level": scores[uid] = member.level
			"aptitude": scores[uid] = d.aptitude.hp+d.aptitude.atk+d.aptitude.def
	_picker(panel,row,"branch",branches,filters)
	_picker(panel,row,"sort",orders,filters)
	panel._button(row,GameText.five_class("tavern.clear"),_reset.bind(panel))
	if not scores.is_empty():
		ids.sort_custom(func(a: String,b: String) -> bool: return scores[a]>scores[b])
	return ids
