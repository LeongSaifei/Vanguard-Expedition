extends SceneTree
## Native receipt: all resources, intro lifecycle, keyboard and already-credited state.
const Game=preload("res://scenes/ui/game_view.tscn")
const Model=preload("res://scripts/models/game_model.gd")
const UI=preload("res://scripts/views/shared/widgets/ui_theme.gd")
var checks:=0
var failures:=0
var native:=DisplayServer.get_name()!="headless"
const OUT:="res://.local/artifacts/offline-receipt-ui/"
func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
 checks+=1
 if value:print("PASS: "+message)
 else:failures+=1;push_error("FAIL: "+message)
func settle(count:=10) -> void:
 for i in count:await process_frame
func capture(game: Control,name: String) -> void:
 if not native:return
 await RenderingServer.frame_post_draw
 game.dialog_window.get_texture().get_image().save_png(OUT+name+".png")
func press(game: Control,key: Key) -> void:
 game.dialog_window.grab_focus()
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=key;event.pressed=pressed;event.window_id=game.dialog_window.get_window_id()
  game.dialog_window.push_input(event,true);await process_frame
 await settle()
func fit(game: Control,message: String) -> void:
 var receipt=game.refs.offline_receipt
 var viewport: Rect2=game.dialog_window.get_visible_rect()
 check(viewport.encloses(game.refs.modal_ok.get_global_rect()) and viewport.encloses(receipt.get_global_rect()),message+": receipt and continue action fit")
 for entry in receipt.entries:
  var card: PanelContainer=receipt.cards[str(entry.id)]
  check(viewport.encloses(card.get_global_rect()) and card.get_global_rect().end.y<=game.refs.modal_scroll.get_global_rect().end.y+1,message+": "+str(entry.name)+" card is fully visible")
func run() -> void:
 DirAccess.make_dir_recursive_absolute(OUT+"frames")
 var game=Game.instantiate();root.add_child(game)
 var model=Model.new();game.render(model.snapshot());game._return_to_camp()
 var receipt=game.refs.offline_receipt
 var original:=model.export_state()
 var normal:={"seconds":10980,"gold":366,"wood":366,"materials":["琥珀 +122","兽皮 +122","灵灰 +122"]}
 game.offline_reward=normal;game.show_offline();await settle(3)
 check(receipt.entries.size()==5 and receipt.rewards.columns==3,"all five credited resources share the same grid")
 check(receipt.intro_playing and receipt.gold.text!="+366","first opening animates the displayed amount")
 check(receipt.status.text=="已自动入账" and game.refs.modal_ok.is_visible_in_tree() and not game.refs.modal_ok.disabled,"credited status and continue remain available throughout the intro")
 await capture(game,"04-entry")
 if native:
  for index in 16:
   await capture(game,"frames/frame_%02d"%index)
   await create_timer(0.065).timeout
 else:await create_timer(1.2).timeout
 await settle()
 check(not receipt.intro_playing and receipt.gold.text=="+366" and receipt.wood.text=="+366","intro settles at the exact credited values")
 for key in ["hide","ash","amber"]:
  check(receipt.cards[key].get_node("Content/Amount").text=="+122" and receipt.cards[key].tooltip_text.is_empty(),"material card has its own name, icon and actual total: "+key)
 fit(game,"normal receipt")
 await capture(game,"05-normal")
 game._close_modal();game.show_offline();await settle(2)
 check(not receipt.intro_playing and receipt.gold.text=="+366","reopening the same receipt shows totals without replaying the intro")
 check(model.export_state()==original,"animation and reopening never credit rewards again")
 game._close_modal()
 var all_resources:={"seconds":28800,"gold":123456789012,"wood":98765432109,"materials":["铁锭 +999999","兽皮 +320","星尘 +320","灵灰 +320","琥珀 +320"],"metals":1}
 game.refs.motion.set_pressed_no_signal(true);game._sync_portrait_playback()
 game.offline_reward=all_resources;game.show_offline();await settle()
 check(not receipt.intro_playing and receipt.gold.text=="+123B" and receipt.wood.text=="+98.7B","reduced motion immediately shows compact final totals")
 check(receipt.entries.size()==8 and receipt.cards.metals.get_node("Content/Amount").text=="+1" and receipt.cards.gold.tooltip_text.is_empty(),"all eight currencies are represented without stock tooltips")
 var largest: Label=receipt.cards.iron.get_node("Content/Amount")
 check(largest.get_theme_font("font").get_string_size(largest.text,HORIZONTAL_ALIGNMENT_LEFT,-1,largest.get_theme_font_size("font_size")).x<=largest.size.x+1,"the longest exact six-digit total fits a four-column receipt")
 check(receipt.note.text.contains("8 小时") and receipt.note.text.contains("上限"),"cap reached is explained without inventing additional production")
 check(game.dialog_window.content_scale_size == receipt.preferred_canvas_size() and game.dialog_window.size.y >= receipt.preferred_canvas_size().y,"batch G #59: offline receipt honors preferred_canvas_size without clamping to DIALOG_SIZE")
 fit(game,"all resources")
 await capture(game,"06-all-resources")
 var actual:=DisplayServer.screen_get_usable_rect(game.get_window().current_screen) if native else Rect2i(0,0,1920,1040)
 for profile in [[Vector2i(1366,740),1.25],[Vector2i(800,560),1.0]]:
  var usable:=Rect2i(actual.position,profile[0])
  game.window_mode.screen_metrics=func(_screen):return {"usable":usable,"scale":profile[1]}
  game.window_mode.set_scale(0.0);await settle()
  fit(game,"screen %s scale %s"%[profile[0],profile[1]])
 game.window_mode.screen_metrics=Callable();game.window_mode.set_scale(0.0)
 game.offline_reward={"seconds":0,"gold":200,"wood":300,"materials":["铁锭 +123"],"metals":1}
 game.show_offline();await settle()
 check(receipt.entries.is_empty() and not receipt.rewards.visible and receipt.get_node("Empty").visible,"no settlement shows an intentional empty state instead of stale or zero-valued reward cards")
 check(receipt.status.text=="暂无收益" and not receipt.intro_playing,"empty state never promises credited resources or plays a reward animation")
 fit(game,"empty receipt")
 await capture(game,"07-empty")
 game.offline_reward={"seconds":90,"gold":0,"wood":0,"materials":["月石 +7"]};game.show_offline();await settle()
 check(receipt.entries.size()==1 and receipt.entries[0].name=="月石" and receipt.cards.extra_0.get_node("Content/Amount").text=="+7","an unfamiliar resource is retained instead of dropped")
 game.refs.motion.set_pressed_no_signal(false);game._sync_portrait_playback()
 var next:=normal.duplicate(true);next.seconds+=1
 game.offline_reward=next;game.show_offline();await settle(3)
 check(receipt.intro_playing,"a new credited receipt has its own bounded intro")
 game.refs.modal_ok.grab_focus();await press(game,KEY_SPACE)
 check(not game.dialog_window.visible and not receipt.intro_playing,"continue closes immediately and stops the intro without waiting")
 check(model.export_state()==original,"continuing during an intro cannot change resources or progression")
 var paid_model=Model.new();paid_model.state.last_seen=1000
 var paid: Dictionary=paid_model.apply_offline(29800)
 var credited: Dictionary=paid_model.export_state()
 game.offline_reward=paid;game.show_offline();await settle(3)
 game.refs.motion.set_pressed_no_signal(true);game._sync_portrait_playback()
 check(not receipt.intro_playing and receipt.gold.text=="+%d"%int(paid.gold),"enabling reduced motion during counting reveals the actual final amount")
 check(paid_model.export_state()==credited,"presenting real offline rewards never credits the model twice")
 for line in paid.get("materials",[]):
  var found:=false
  for entry in receipt.entries:
   var card: PanelContainer=receipt.cards[str(entry.id)]
   found=found or (String(entry.name)+" "+card.get_node("Content/Amount").text)==str(line)
  check(found,"actual material payout is represented: "+str(line))
 game._close_modal();game.show_modal("普通说明","普通对话仍使用原来的正文与按钮。")
 check(game.refs.modal_body.visible and not receipt.visible and game.window_mode.dialog_canvas==game.window_mode.Layout.DIALOG_SIZE,"ordinary dialogs retain their original canvas and body")
 game._close_modal();game.reset_session()
 check(receipt.entries.is_empty() and not receipt.intro_playing,"a new session clears the previous receipt and animation state")
 game.refs.motion.set_pressed_no_signal(false);game._sync_portrait_playback()
 game.offline_reward=paid;game.show_offline();await settle(3)
 check(receipt.intro_playing,"a new session can introduce its first receipt even if its totals match an earlier session")
 game._close_modal()
 var hub_model = Model.new()
 game.bind_snapshot_source(hub_model.project_domains)
 game.refresh_model_projection()
 check(game.SHELL_DOMAINS.has("hub") and game.presentation.has("camp_hub"),"batch G #64: SHELL_DOMAINS includes hub so presentation always carries camp_hub")
 var decree_name := String((game.presentation.get("camp_hub", {}) as Dictionary).get("decree_name", ""))
 game.offline_reward={"seconds":3600,"gold":120,"wood":60}
 game.show_offline();await settle(2)
 check(not decree_name.is_empty() and receipt.note.visible and receipt.note.text.contains(decree_name),"batch G #64: offline receipt displays active decree bonus tag from camp_hub projection")
 game._close_modal()
 game.offline_reward={"seconds":28800,"gold":6000,"wood":720,"handbooks":5000,"xp_team_0":100,"drops":{"ok":true,"materials":{"dust":48},"plan":{"receipt":{"stored":40,"held":3,"salvaged":5,"paused":0,"auto_gain":{"stone":7}}}}}
 game.show_offline();await settle(3)
 check(not receipt.note.text.contains("100"),"legacy team XP is not a single-squad payout")
 for amount in ["5000","40","3","5","48","7"]:
  check(receipt.note.visible and receipt.note.text.contains(amount),"certified payout detail "+amount)
 fit(game,"certified receipt")
 game._close_modal();game.free();await process_frame
 print("OFFLINE_RECEIPT: %d checks, %d failures (%s)"%[checks,failures,"native" if native else "headless"])
 quit(1 if failures else 0)
