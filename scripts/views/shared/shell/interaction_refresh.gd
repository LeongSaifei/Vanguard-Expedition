extends Node
## One gate per management window. Only presentation is queued, never a transaction.
var _buttons := {}
var _requests := {}
var _pointer := false
var _window: Window
var _editing: LineEdit


func _ready() -> void:
	_window = get_window()
	set_process(false)
	_window.window_input.connect(_window_event)
	_window.focus_exited.connect(_cancel_press)
	_window.visibility_changed.connect(_cancel_press)
	get_tree().node_added.connect(_watch)
	for button: Node in _window.find_children("*", "BaseButton", true, false):
		_watch(button)


func _watch(node: Node) -> void:
	if node is BaseButton and node.get_window() == _window:
		if not node.button_down.is_connected(_down.bind(node)):
			node.button_down.connect(_down.bind(node))
			node.button_up.connect(_up.bind(node.get_instance_id()))
	elif node is LineEdit and node.get_window() == _window:
		if not node.text_changed.is_connected(_edited.bind(node)):
			node.text_changed.connect(_edited.bind(node))
			node.text_submitted.connect(_submitted.bind(node))


func _edited(_text: String, field: LineEdit) -> void:
	if field.has_focus():
		_editing = field


func _submitted(_text: String, field: LineEdit) -> void:
	if _editing == field:
		_editing = null


func _down(button: BaseButton) -> void:
	_buttons[button.get_instance_id()] = button


func _up(id: int) -> void:
	_buttons.erase(id)


func _window_event(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer = event.pressed


func _cancel_press() -> void:
	_pointer = false
	_buttons.clear()
	_editing = null


func _busy() -> bool:
	if not _window.visible:
		return false
	if is_instance_valid(_editing) and _editing.is_visible_in_tree() and _editing.has_focus():
		return true
	_editing = null
	if _pointer or _window.gui_is_dragging():
		return true
	for id: int in _buttons.keys():
		var button: Variant = _buttons[id]
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
			return true
		_buttons.erase(id)
	return false


func postpone(callback: Callable) -> bool:
	if not _busy():
		_requests.erase(callback)
		return false
	_requests[callback] = true
	set_process(true)
	return true


func _process(_delta: float) -> void:
	if _busy():
		return
	set_process(false)
	var work := _requests.keys()
	_requests.clear()
	for callback: Callable in work:
		if callback.is_valid():
			callback.call()
