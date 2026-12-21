extends RefCounted
## Coverage and scale contracts for resource imagery in the real UI scene.
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
const ResourceText=preload("res://scripts/views/shared/widgets/resource_text.gd")
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const Dock=preload("res://scripts/views/camp/dock/camp_dock.gd")
const Data=preload("res://scripts/models/game_data.gd")
func run(tree: SceneTree,check: Callable) -> void:
 var paths: Dictionary={}
 var host:=Control.new();host.theme=UI.create();tree.root.add_child(host)
 var row:=ResourceText.new();host.add_child(row);row.size=Vector2(600,40)
 var values: Dictionary={}
 for key in ResourceText.NAMES:
  var texture:=UI.icon(UI.resource_symbol(key));paths[texture.resource_path]=true;values[key]=321
  var icon:=UI.icon_rect(UI.resource_symbol(key))
  check.call(icon.tooltip_text==ResourceText.NAMES[key] and icon.mouse_filter==Control.MOUSE_FILTER_PASS,"resource: icon identifies "+str(key))
  icon.free()
  check.call(texture.get_size()==Vector2(48,48),"resource: high-density texture covers "+str(key))
 row.set_amounts(values)
 await tree.process_frame
 check.call(paths.size()==8,"resource: all eight resources have distinct artwork, no generic forge fallback")
 check.call(row.get_parsed_text().replace(UI.Typography.KEEP_TOGETHER, "").count("  321")==8 and not row.get_parsed_text().contains("金币"),"resource: amounts render inline image positions and numeric values")
 check.call(row.tooltip_text.is_empty() and row.source_text.contains("星尘") and not row.hint_underlined and row.focus_mode==Control.FOCUS_NONE,"resource: plain descriptions remain available without dotted underlines or extra keyboard stops")
 row.set_value("金币 15 [url=https://example.invalid]不要打开[/url]")
 check.call(row.get_parsed_text().contains("[url=https://example.invalid]不要打开[/url]"),"resource: arbitrary presentation text is displayed literally")
 row.add_theme_font_size_override("normal_font_size",13)
 var mix := "按[[icon:controls/search|查找]]查看[[level:5]]，花[[icon:gold]] 8。"
 UI.set_copy(row,mix)
 check.call(row.get_parsed_text().replace(UI.Typography.KEEP_TOGETHER, "")=="按   查看 Lv 5，花   8。" and row.get_theme_font_size("normal_font_size")==13
  and UI.Icons.text_texture("controls/search",13).get_size()==Vector2(13,13)
  and UI.Icons.text_texture("gold",13).get_size()==Vector2(13,13),
  "resource: paragraphs mix regular icons, resources and levels at their exact font size")
 var plain:=Label.new()
 UI.set_copy(plain,mix)
 check.call(plain.text=="按查找查看Lv 5，花金币 8。","resource: text-only controls retain the icon alternative text")
 plain.free()
 row.set_value("[[term:VERBS/buy]]")
 check.call(row.get_parsed_text()=="购入","resource: amount rows resolve glossary IDs in text-only labels too")
 var pair:=HBoxContainer.new()
 var side:=UI.icon_rect("controls/search",16)
 var caption:=Label.new()
 caption.add_theme_font_size_override("font_size",17)
 caption.text="图鉴"
 pair.add_child(caption)
 pair.add_child(side)
 host.add_child(pair)
 UI.Typography.bind_icon_row(pair)
 await tree.process_frame
 check.call(side.texture.get_size()==Vector2(17,17) and side.custom_minimum_size==Vector2(17,17),
  "resource: horizontal rows also match a registered icon placed after the caption")
 host.free()
 var game:=Game.instantiate();tree.root.add_child(game)
 check.call(game.codex_page == null and game.achievement_page == null, "camp shell does not mount the books")
 game._navigate("codex")
 var gallery: Dictionary = game.character_library.entries
 check.call(is_same(gallery, game.expedition._library.entries) and is_same(gallery, game.pages.codex.library.entries), "mounted pages share one character gallery index")
 check.call(gallery.is_read_only() and gallery.values()[0].is_read_only(), "shared character gallery and its records are read-only")
 var model:=Model.new();model.state.camp=8;model.state.gold=100000;model.state.wood=1000
 for material in Data.MATERIALS:
  if material.id!="wood":model.state.materials[material.id]=333
 game.render(model.snapshot());game._navigate("roster");game._select_hero("knight")
 game.management_window.size=Vector2i(1520,900)
 await tree.process_frame;await tree.process_frame
 # Header coverage, abbreviation boundaries and actual font fit at the dock canvas size.
 for sample in [[0,"0"],[999,"999"],[1000,"1K"],[10000,"10K"],[12500,"12.5K"],[999999,"999K"],[1000000,"1M"],[999999999,"999M"],[1000000000,"1B"],[10000000000,"10B"],[1000000000000,"1T"]]:
  check.call(Dock.compact_amount(sample[0])==sample[1],"resource: compact stock formats "+str(sample[0]))
 var dock=game.camp_dock
 dock.size=Vector2(1280,160);dock.arrange()
 var common: Dictionary=model.project_domains(["common"]).snapshot
 dock.present_resources(common)
 for entry in dock.RESOURCES:
  var key:=String(entry.key)
  var target: Control=game.refs[key+"_icon"] if dock.BASE_RESOURCES.has(key) else dock._materials_rows[key].button
  target.mouse_entered.emit()
  check.call(dock._topbar_ribbons.material_name.text==UI.Resources.display_name(key),"resource: hover identifies "+key)
  target.mouse_exited.emit()
  if key in model.state.materials:
   check.call(dock._materials_rows[key].amount.text=="333","resource: dock shows "+key+" without material detail rows")
 dock.close_ribbons()
 var stock_snapshot:=model.snapshot()
 stock_snapshot.gold=999951234;stock_snapshot.wood=10000000000;stock_snapshot.metals=2
 dock.present_resources(stock_snapshot)
 check.call(dock.RESOURCES.size()==ResourceText.NAMES.size() and game.refs.gold.text=="999M" and game.refs.wood.text=="10B" and game.refs.metals.text.ends_with("/5"),"resource: header covers all eight stocks and abbreviates large non-round values")
 var previous_end: float=1280.0/2.0+dock.TAB_WIDTH
 for entry in dock.RESOURCES:
  var label: Label=game.refs[entry.key]
  var icon: TextureRect=game.refs[entry.key+"_icon"]
  var expected:=333 if entry.key in ["iron","hide","dust","ash","amber"] else 0
  if expected>0:check.call(label.text==str(expected),"resource: header reads material stock for "+entry.key)
  if dock.BASE_RESOURCES.has(entry.key):
   check.call(label.visible and icon.visible and icon.position.x>=previous_end and label.get_rect().end.x<=1280 and label.position.x>=icon.get_rect().end.x,"resource: base header slots stay clear of navigation and adjacent resources for "+entry.key)
   previous_end=label.get_rect().end.x
   var font: Font=label.get_theme_font("font")
   var font_size:=label.get_theme_font_size("font_size")
   check.call(icon.texture.get_size()==Vector2.ONE*font_size,"resource: the dock matches its compact amount font")
   check.call(font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x<=label.size.x,"resource: content-sized amount fits its actual font")
  else:
   check.call(not label.visible and not icon.visible and dock._materials_rows.has(entry.key) and dock._materials_rows[entry.key].amount.text==label.text,"resource: advanced material folds cleanly into secondary menu for "+entry.key)
 check.call(dock._materials_popup!=null and dock._materials_rows.size()==6,"resource: clicking Gold/Wood reveals all six advanced materials inside the Washi popover")
 for width in [800,1024,1280]:
  dock.size.x=width;dock.arrange()
  var boxes: Array[Rect2]=[]
  for entry in dock.RESOURCES:
   var label: Label=dock.refs[entry.key]
   if not label.visible:continue
   var icon: TextureRect=dock.refs[entry.key+"_icon"]
   var box:=Rect2(icon.position,Vector2(label.get_rect().end.x-icon.position.x,icon.size.y))
   check.call(box.position.x>=width/2.0+dock.TAB_WIDTH and box.end.x<=width and box.position.y>=0 and box.end.y<=dock.TOP,"resource: wrapped stock stays inside its header at "+str(width))
   for other in boxes:check.call(not box.intersects(other),"resource: compact stock groups never overlap")
   boxes.append(box)
 dock.size.x=1280;dock.arrange()
 var portrait=game.refs.roster_browser.portrait_view
 var scale_before: Vector2=portrait.preview.actor.scale
 portrait.action_picker.select(portrait.action_picker.item_count-1)
 portrait.play_selected()
 check.call(portrait.idle_only and portrait.preview.actor.animation==portrait.library.default_action(portrait.character_id) and portrait.preview.actor.scale==scale_before,"residence: action changes keep the idle pose and portrait scale")
 check.call(portrait.stage.focus_mode==Control.FOCUS_NONE and portrait.stage.tooltip_text.is_empty(),"residence: stage has no action viewer entry point")
 check.call(game.refs.roster_browser.level_badge.text=="Lv 1" and game.roster_cards.values()[0].level_badge.stamp.text=="Lv","levels: the residence drawer draws the same level prefix in the residence drawer and card")

 var upgrade: Button = game.refs.upgrade
 check.call(upgrade.text == "修习至 Lv 2" and upgrade.has_meta(&"_level_copy"), "levels: the native training button uses shared level shaping")
 var sample := Label.new()
 sample.add_theme_color_override("font_color", Color.SADDLE_BROWN)
 UI.set_copy(sample, "达到 Lv 12 后解锁。")
 check.call(sample.has_meta(&"_level_copy"), "levels: ordinary body copy shapes embedded levels")
 UI.set_copy(sample, "现在可扩建。")
 check.call(not sample.has_meta(&"_level_copy") and sample.get_theme_color("font_color") == Color.SADDLE_BROWN,
  "levels: reverting to plain copy restores the native theme color")
 sample.free()

 check.call(game.refs.gold.tooltip_text.is_empty() and game.refs.gold_icon.tooltip_text=="金币","resource: only the header icon names the resource")
 game.render(model.snapshot())
 var browser=game.refs.roster_browser
 check.call(game.refs.search.icon_expand_mode!=LineEdit.EXPAND_MODE_FIT_TO_TEXT
  and game.refs.search.right_icon.get_size()==Vector2.ONE * game.refs.search.get_theme_font_size("font_size")
  and game.refs.search.get_combined_minimum_size().y<=44,
  "resource: the search icon is registered at the input's font size without changing field height")
 check.call(not browser.balance.visible and _icon_count(game.refs.upgrade_preview)==1 and game.refs.upgrade_preview.tooltip_text.is_empty(),"resource: residence prioritizes actual cost and shows no tooltip for affordable costs")
 browser.set_growth_tab_silent(1)
 check.call(_icon_count(game.refs.forge_preview)==2 and game.refs.forge_preview.source_text.contains("铁锭"),"resource: enhancement cost shows both currency and the correct material")
 var action=game.refs.forge
 game.render(model.snapshot());game.render(model.snapshot())
 check.call(action==game.refs.forge and _icon_count(game.refs.forge_preview)==2 and not game.refs.forge_preview.get_parsed_text().contains("[hint"),"resource: repeated snapshots never recreate actions or double-format resource markup")
 game._navigate("camp")
 var camp=game.pages.camp
 for key in ["gold","wood"]:
  var icon: TextureRect=camp.overview.get_node("Income/"+key.capitalize()+"/Icon")
  check.call(UI.Icons.symbol_of(icon.texture)==UI.resource_symbol(key) and icon.texture.get_meta("icon_surface",&"")==&"dark_color","resource: hourly income uses the canonical dark-surface icon for "+key)
 check.call(camp.materials.get_child_count()==7,"resource: stock covers every material line and mithril")
 var stock_symbols: Dictionary={}
 for tile in camp.materials.get_children():
  var sym: String=UI.Icons.symbol_of(tile.get_child(0).get_child(0).get_child(0).texture)
  if not sym.is_empty():stock_symbols[sym]=true
 check.call(stock_symbols.size()==7 and not stock_symbols.has("forge"),"resource: stock never substitutes a forge for a specific material")
 # Large inventories must never force stock cards past the scroll viewport.
 var large_stock:=model.snapshot()
 for entry in large_stock.material_rows:entry.amount=999999999
 camp.present_materials(large_stock)
 await tree.process_frame;await tree.process_frame
 for tile in camp.materials.get_children():
  var amount: Label=tile.get_node("Body/Heading/Amount")
  if tile.name != "metal":
   check.call(amount.text=="999M" and tile.tooltip_text.is_empty(),"resource: stock cards abbreviate without inventory tooltips")
 camp.present_materials(model.snapshot())
 for tile in camp.materials.get_children():
  if tile.name == "dust":
   check.call(tile.get_node("Body/Rate").text=="—" and tile.get_node("Body/Rate").tooltip_text.is_empty(),"resource: inactive production uses quiet dash with no tooltip")
 game._navigate("achievements")
 var book=game.pages.achievements
 var public_rewards:=true;var secret_rewards:=true
 for card in book.cards.values():
  if card.badge.is_masked():secret_rewards=secret_rewards and not card.reward.visible
  elif not card.reward.source_text.is_empty():public_rewards=public_rewards and _icon_count(card.reward)>0
 check.call(public_rewards and secret_rewards,"resource: achievement rewards use icons while undiscovered rewards stay hidden")
 game._navigate("expedition")
 var expedition=game.expedition
 expedition.set_map(null,[{"id":"reward_test","label":"测试关卡","reward":{"gold":45,"wood":23,"metals":1},"available":true,"position":Vector2(.5,.5)}],"reward_test")
 check.call(_icon_count(expedition.reward_label)==3 and expedition.reward_label.source_text.contains("45"),"resource: stage preview covers gold, wood and first-clear mithril")
 expedition.battle_layer.set_snapshot({"settlement":{"won":true,"gold":87,"wood":39,"metals":2,"materials":{"iron":4},"items":{"makie_inro":1},"curio_id":"makie_inro"}})
 var loot: HBoxContainer = expedition.battle_layer.settle_loot_row
 check.call(loot.get_child_count()==5 and loot.get_node("gold/Amount").text=="+87" and loot.get_node("iron/Amount").text=="+4","resource: settlement aligns actual paid currencies, bonus materials and items")
 var gold_icon: Button = loot.get_node("gold/Icon")
 gold_icon.pressed.emit()
 check.call(gold_icon.icon.get_size()==Vector2(24,24) and expedition.battle_layer.settle_loot_name.text==gold_icon.accessibility_name,"resource: a reward icon reveals its name when activated")
 expedition.battle_layer.set_snapshot({"settlement":{"won":true,"first_clear":false,"xp":12,"oil_drop":true,"wood":8}})
 var bonus: String = expedition.battle_layer.settle_bonus_lbl.source_text
 check.call(bonus.contains("+12") and not bonus.contains("磨刀油") and not expedition.battle_layer.settle_note.visible,"resource: class repeat shows XP without retired oil or legacy percentage")
 expedition.battle_layer.set_snapshot({"settlement":{"won":true,"first_clear":true,"gold":8,"wood":4,"metals":0}})
 check.call(not expedition.battle_layer.settle_note.text.contains("秘银"),"resource: ordinary first clears never promise a mithril reward")
 expedition.battle_layer.set_snapshot({"settlement":{"won":true,"first_clear":true,"gold":48,"wood":24,"metals":1}})
 check.call(expedition.battle_layer.settle_note.text=="首通" and loot.get_node("metals/Amount").text=="+1" and loot.get_child_count()==3,"resource: first clear status and its credited mithril are shown separately")
 expedition.battle_layer.set_snapshot({"settlement":{"won":true,"first_clear":true,"gold":48,"wood":24,"metals":0,"metals_overflow":1}})
 check.call(expedition.battle_layer.settle_note.text.contains("秘银满") and expedition.battle_layer.settle_note.tooltip_text.is_empty() and loot.get_child_count()==2,"resource: full mithril stock shows the cap explanation and only actually credited currencies")
 var before:=model.export_state()
 var receipt=game.refs.offline_receipt
 receipt.set_motion_enabled(false)
 game.offline_reward={"seconds":1800,"gold":1200,"wood":800};game.show_offline()
 check.call(receipt.visible and not game.refs.modal_body.visible and receipt.gold.text=="+1,200" and receipt.wood.text=="+800" and UIIcons.symbol_of(receipt.get_node("Rewards/Gold/Content/Caption/Icon").texture)=="coin" and UIIcons.symbol_of(receipt.get_node("Rewards/Wood/Content/Caption/Icon").texture)=="wood" and receipt.get_node("Rewards/Gold/Content/Caption/Icon").texture.get_size()==Vector2(24,24),"resource: offline receipt shows actual credited values and canonical currency imagery")
 game.offline_reward={"seconds":28800,"gold":123456789012,"wood":98765432109,"materials":["铁锭 +640","星尘 +320"],"metals":1};game.show_offline()
 await tree.process_frame;await tree.process_frame
 check.call(receipt.gold.text=="+123B" and receipt.wood.text=="+98.7B" and receipt.get_node("Rewards/Gold").tooltip_text.is_empty() and receipt.get_node("Rewards/Wood").tooltip_text.is_empty(),"resource: large offline totals stay compact without stock tooltips")
 check.call(receipt.entries.size()==5 and receipt.cards.iron.visible and receipt.cards.dust.visible and receipt.cards.metals.visible and receipt.cards.iron.get_node("Content/Amount").text=="+640" and receipt.cards.dust.get_node("Content/Amount").text=="+320" and receipt.cards.metals.get_node("Content/Amount").text=="+1","resource: offline receipt includes every credited material and mithril in the same resource grid without granting rewards")
 var dialog_rect: Rect2=game.dialog_window.get_visible_rect()
 check.call(dialog_rect.encloses(receipt.get_global_rect()) and dialog_rect.encloses(game.refs.modal_ok.get_global_rect()),"resource: large offline rewards cannot push the receipt or its continue action outside the dialog")
 var offline_model:=Model.new()
 offline_model.state.last_seen=1000
 var paid:=offline_model.apply_offline(29800)
 var credited:=offline_model.export_state()
 receipt.present(paid)
 var all_paid_materials:=true
 for entry in paid.get("materials",[]):
  var found:=false
  for credit in receipt.entries:
   var card: PanelContainer=receipt.cards[str(credit.id)]
   found=found or (card.visible and (String(credit.name)+" "+card.get_node("Content/Amount").text)==str(entry))
  all_paid_materials=all_paid_materials and found
 check.call(not paid.get("materials",[]).is_empty() and all_paid_materials and receipt.rewards.visible and offline_model.export_state()==credited,"resource: the actual model's offline material payout appears without a second credit")
 receipt.present({"seconds":0,"gold":123,"wood":456,"materials":["铁锭 +640"],"metals":1})
 check.call(not receipt.rewards.visible and receipt.entries.is_empty() and receipt.gold.text=="+0" and receipt.get_node("Empty").visible, "resource: a receipt without settlement clears previous material cards and shows its empty state")
 game._close_modal();game.show_offline()
 check.call(model.export_state()==before,"resource: showing resource imagery never grants or spends resources")
 game._close_modal();game.show_modal("说明","金币用于修习，木材用于扩建。")
 check.call(game.refs.modal_body.visible and not receipt.visible and not game.refs.modal_body.text.contains("[img ") and game.window_mode.dialog_canvas==game.window_mode.Layout.DIALOG_SIZE,"resource: explanatory dialogs restore their full layout after the compact receipt")
 game._close_modal()
 var reward_card: Dictionary = game.achievement_page.cards.first_party
 check.call(_icon_count(reward_card.reward)>0, "resource: achievement cards show the authored reward with its icon")
 game.free();await tree.process_frame

static func _icon_count(view: RichTextLabel) -> int:
 var count: int = view._copy.count("[[icon:") if view._parts.is_empty() else 0
 for part in view._parts:
  count += String(part[0]).count("[[icon:")
 return count
