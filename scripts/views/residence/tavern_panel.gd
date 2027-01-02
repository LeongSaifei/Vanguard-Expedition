extends RefCounted
## Render persistent candidates and confirm an exact dismissal quote.
const UI = preload("res://scripts/views/shared/widgets/ui_theme.gd")
const Dossier = preload("res://scripts/views/residence/five_class_character_sheet.gd")
const CopyFormat = preload("res://scripts/contracts/copy_format.gd")


const PER_PAGE := 6


static func _switch(value: String, panel: CanvasLayer) -> void:
	panel.market_area = value
	panel.scroll.scroll_vertical = 0
	panel.status.hide()
	_toggle(panel, "")


static func _turn(panel: CanvasLayer, index: int) -> void:
	panel.market_page = index
	_toggle(panel, "")


static func render(panel: CanvasLayer, parent: Control) -> void:
	panel._operations(parent, ["hire","manage"], {"hire":"nav.hire", "manage":"nav.mgmt"}, panel.market_area, _switch.bind(panel))
	var limit: int = panel._roster_limit()
	var count_text := GameText.five_class("market.roster_count") % [panel.state.roster.size(), limit]
	var header := Dossier.line(parent, 17)
	Dossier.label(header, count_text, &"section", 16, Dossier.PINE)
	var queued: int = panel.state.five_class.get("waiting_recruits", []).size()
	if queued > 0: Dossier.label(header, GameText.five_class("tavern.waiting") % queued, &"caption", 14, UI.SEAL, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if panel.market_area == "manage":
		_members(panel, parent)
		return
	if panel.state.roster.size() >= limit:
		Dossier.label(header, GameText.five_class("market.roster_full"), &"caption", 14, UI.SEAL)
	var guide_key := "tavern.first_team"
	Dossier.label(header, GameText.five_class(guide_key), &"caption", 15, Dossier.MUTED_INK).name = "TavernTeamGuide"
	Dossier.space(header)
	if panel.state.get("squad_gift_available", false):
		panel._text(parent, GameText.five_class("tavern.squad_gift"))
		var rewards: Control = panel._row(parent)
		for job: String in ["knight", "rogue", "mage", "ranger", "cleric"]:
			var button: Button = panel._act(rewards, panel.catalog.roles[job].name, "five_squad_gift", job)
			button.name = "SquadGift_" + job
	var t: Dictionary = panel.state.tavern
	Dossier.label(header, GameText.five_class("tavern.stock") % [t.free, panel.state.get("tavern_bonus", 0)], &"caption", 15, Dossier.MUTED_INK)
	panel._act(header,GameText.five_class("tavern.refresh"),"five_tavern_refresh",str(t.serial))
	if not panel.state.five_class.first_used:
		var first := Dossier.column(Dossier.paper(parent, Dossier.SAGE, 13, 9), 5)
		var heading := Dossier.line(first, 16)
		Dossier.label(heading, GameText.five_class("nav.first"), &"section", 17, Dossier.PINE)
		var options := GridContainer.new()
		options.columns = 3
		UI.set_spacing(options, 10, 6)
		first.add_child(options)
		var blocked := ""
		for id: String in panel.catalog.roles:
			if not panel.state.roster.values().any(func(row: Dictionary) -> bool: return row.archetype == id):
				var action: Button = panel._candidate(options, id, "five_first")
				if action.disabled: blocked = action.get_meta("growth_offer").reason
		if not blocked.is_empty(): Dossier.label(heading, blocked, &"caption", 14, Dossier.MUTED_INK)
		if options.get_child_count() == 0: first.get_parent().hide()
	var top := Dossier.line(parent, 14)
	Dossier.label(top, GameText.five_class("nav.hire"), &"heading", 18, Dossier.PINE)
	Dossier.label(top, GameText.five_class("panel.recruit.2"), &"caption", 14, Dossier.MUTED_INK)
	if t.offers.is_empty(): panel._text(parent, GameText.five_class("tavern.empty"))
	for id: String in t.offers:
		var item: Dictionary = t.offers[id]
		var paper := Dossier.paper(parent, Dossier.SAGE if item.locked else Dossier.CREAM, 14, 6)
		var row := Dossier.line(paper, 14)
		var form: Dictionary = panel.model.class_appearance(item.origin, {})
		var visual: String = form.visual
		var portrait := TextureRect.new()
		portrait.name = "TavernPortrait_"+id
		portrait.texture = Dossier.character_texture(panel.host.character_library,visual)
		portrait.custom_minimum_size = Vector2(48,48)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(portrait)
		var job: String = panel.catalog.heroes[item.origin].role
		var tier := GameText.five_class(panel.APT_TIER_KEYS[item.quality])
		var caption := CopyFormat.meta(form.name, CopyFormat.meta(job,tier))
		var identity: Button = panel._button(row, caption, panel._open_candidate.bind(item.origin, id))
		identity.name = "TavernOffer_" + id
		identity.autowrap_mode = TextServer.AUTOWRAP_OFF
		identity.custom_minimum_size.x = 172
		identity.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Dossier.apply_style(identity, {"normal":Dossier.surface(Color.TRANSPARENT, 4, 4, false)}, {"font_color":Dossier.PINE})
		_compare(panel, row, item)
		Dossier.space(row)
		var toggle: Button = panel._act(row,GameText.five_class("tavern.unlock" if item.locked else "tavern.lock"),"five_tavern_lock",id)
		toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		Dossier.style_button(toggle, item.locked)
		var recruit: Button = panel._short_action(row, GameText.five_class("nav.buy"), "five_hire", id)
		recruit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var quote: Dictionary = recruit.get_meta("growth_offer")
		if quote.cost > 0:
			var ink := UI.SEAL if int(panel.state.gold) < quote.cost else Dossier.PINE
			var price := Dossier.resource(row, "gold", CopyFormat.amount_exact(quote.cost), ink, 16)
			price.get_parent().custom_minimum_size.x = 95
			row.move_child(price.get_parent(), -2)
		elif recruit.disabled:
			var reason := Dossier.label(row, quote.reason, &"caption", 14, UI.SEAL, true)
			reason.custom_minimum_size.x = 112
			row.move_child(reason, -2)


static func _compare(panel: CanvasLayer, row: Control, item: Dictionary) -> void:
	var stats := Dossier.line(row, 14)
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var a: Dictionary = item.aptitude
	var best := ""
	var score := -1
	for uid: String in panel.state.roster:
		var role: String = panel.state.roster[uid].archetype
		if item.origin not in panel.catalog.roles[role].ids: continue
		var other: Dictionary = panel.state.five_class.members[uid].aptitude
		var total := int(other.hp + other.atk + other.def)
		if total > score:
			best = uid
			score = total
	var base: Dictionary = {} if best.is_empty() else panel.state.five_class.members[best].aptitude
	var reference := ""
	if not base.is_empty():
		reference = GameText.five_class("tavern.reference") % panel._member_caption(best) + "\n" + GameText.five_class("tavern.stats") % [base.hp, base.atk, base.def]
	for key: String in ["hp", "atk", "def"]:
		var col := Dossier.column(stats, 1)
		var entry := "aptitude." + key
		var title := GameText.five_class(entry) + " " + str(int(a[key]))
		Dossier.label(col, title, &"body", 16, UI.INK)
		if not base.is_empty():
			var n := int(a[key] - base[key])
			var ink := UI.SEAL if n < 0 else Dossier.LEAF if n > 0 else UI.MUTED
			var delta := Dossier.label(col, CopyFormat.signed_int(n) if n else "—", &"caption", 14, ink)
			delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not base.is_empty():
		Dossier.label(stats, GameText.five_class("tavern.compare") % panel._member_caption(best, false), &"caption", 13, UI.MUTED)
		stats.accessibility_description = reference
		stats.mouse_filter = Control.MOUSE_FILTER_STOP
		for child: Control in stats.find_children("*", "Control", true, false): child.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _members(panel: CanvasLayer, parent: Control) -> void:
	var ids := _filter(panel,parent)
	if ids.is_empty():
		panel._text(parent,GameText.five_class("tavern.none"))
		return
	var pages := ceili(float(ids.size()) / PER_PAGE)
	panel.market_page = clampi(panel.market_page, 0, pages - 1)
	var pager: Control = panel._row(parent)
	if pages > 1:
		panel._button(pager, GameText.gear_workshop("prev"), _turn.bind(panel, panel.market_page - 1)).disabled = panel.market_page == 0
		panel._text(pager, GameText.five_class("tavern.page") % [ids.size(), panel.market_page + 1, pages])
		panel._button(pager, GameText.gear_workshop("next"), _turn.bind(panel, panel.market_page + 1)).disabled = panel.market_page + 1 == pages
	var start: int = PER_PAGE * panel.market_page
	ids = ids.slice(start, start + PER_PAGE)
	_preview(panel, pager, "batch:" + ",".join(ids))
	for uid: String in ids:
		var d: Dictionary = panel.state.five_class.members[uid]
		var card := Dossier.paper(parent, Dossier.SAGE if d.get("favorite", false) else Dossier.CREAM, 10, 7)
		var line := HFlowContainer.new()
		card.add_child(line)
		UI.set_spacing(line, 10, 7)
		var apt: Dictionary = d.aptitude
		var info := GameText.five_class("tavern.stats") % [apt.hp,apt.atk,apt.def]
		var role: String = panel.catalog.roles[panel.state.roster[uid].archetype].name
		panel._button(line, panel._member_caption(uid), panel._open_member.bind(uid)).custom_minimum_size.x = 150
		panel._text(line,CopyFormat.join_meta([role,GameText.five_class(panel.APT_TIER_KEYS[d.quality]),info])).autowrap_mode = TextServer.AUTOWRAP_OFF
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
		var confirm: Button = panel._button(parent,GameText.five_class("tavern.confirm") % q.ids.size(),_submit.bind(panel,q.confirm,title))
		UI.style_seal_button(confirm)
	panel._button(parent,GameText.five_class("tavern.cancel"),_toggle.bind(panel,""))


static func _submit(panel: CanvasLayer, token: String, title: String) -> void:
	panel.tavern_confirm = ""
	panel._use("five_dismiss",token,title)


static func _change(value: String, panel: CanvasLayer, field: String) -> void:
	var filters: Dictionary = panel.get_meta("tavern_filters",{})
	filters[field] = value.strip_edges()
	panel.market_page = 0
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
	panel.market_page = 0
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
	panel._button(row, GameText.five_class("tavern.find"), func() -> void: _change(search.text,panel,"name"))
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
