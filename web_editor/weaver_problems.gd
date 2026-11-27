@tool
extends Button
class_name WeaverProblems

#
# Toolbar problem counter of the WeaveRD panel: an error icon with a count and a warning icon with a count.
# Clicking it opens the list of problems:
#  - Web problems: the errors and warnings of WeaverWeb.validate() (WeaverModel.issues). Live: they follow the web and
#    can't be cleared. Clicking one about a node focuses its card.
#  - Reported errors: failures of actions the user did (report()), oldest first, with the time they were reported. An
#    identical error bumps a ×N counter instead of adding a row. Clear empties them. Kept for the editor session only.
#

const POPUP_SIZE := Vector2i(680, 420)

var model: WeaverModel
var canvas: WeaverCanvas

# { text: String, time: String, count: int }, oldest first.
var reported: Array = []

var _error_icon: TextureRect
var _error_count: Label
var _warning_icon: TextureRect
var _warning_count: Label
var _none: Label
var _popup: PopupPanel
var _list: VBoxContainer


func setup(p_model: WeaverModel, p_canvas: WeaverCanvas) -> WeaverProblems:
	model = p_model
	canvas = p_canvas
	flat = true
	focus_mode = Control.FOCUS_NONE
	pressed.connect(open_list)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(row)
	_error_icon = _icon("StatusError")
	row.add_child(_error_icon)
	_error_count = _label(WeaverStyle.INVALID)
	row.add_child(_error_count)
	_warning_icon = _icon("StatusWarning")
	row.add_child(_warning_icon)
	_warning_count = _label(Color.TRANSPARENT)
	row.add_child(_warning_count)
	_none = _label(WeaverStyle.MUTED_TEXT)
	_none.text = "No problems"
	row.add_child(_none)
	row.minimum_size_changed.connect(func(): custom_minimum_size = row.get_combined_minimum_size() + Vector2(8, 0))

	_popup = PopupPanel.new()
	_popup.size = POPUP_SIZE
	add_child(_popup)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(POPUP_SIZE) - Vector2(16, 16)
	_popup.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)

	refresh()
	return self


# Adds an action failure to the reported errors.
func report(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	var time := Time.get_time_string_from_system()
	for entry in reported:
		if entry.text == text:
			entry.count += 1
			entry.time = time
			refresh()
			return
	reported.append({ "text": text, "time": time, "count": 1 })
	refresh()

func clear_reported() -> void:
	reported.clear()
	refresh()

func web_problems() -> Array:
	return model.issues if model != null and model.has_web() else []

func error_count() -> int:
	return web_problems().filter(func(i): return i.severity == "error").size() + reported.size()

func warning_count() -> int:
	return web_problems().filter(func(i): return i.severity != "error").size()

# Updates the counts, and the list when it is open.
func refresh() -> void:
	var errors := error_count()
	var warnings := warning_count()
	_error_icon.visible = errors > 0
	_error_count.visible = errors > 0
	_error_count.text = str(errors)
	_warning_icon.visible = warnings > 0
	_warning_count.visible = warnings > 0
	_warning_count.text = str(warnings)
	_none.visible = errors == 0 and warnings == 0
	tooltip_text = "No problems in the web and no reported errors." if _none.visible else \
			"%d error%s, %d warning%s. Click to see them." % [errors, "" if errors == 1 else "s", warnings, "" if warnings == 1 else "s"]
	if _popup.visible:
		_fill_list()

func open_list() -> void:
	_fill_list()
	var at := get_screen_position() + Vector2(0, get_global_rect().size.y)
	_popup.popup(Rect2i(Vector2i(at), POPUP_SIZE))

func is_list_open() -> bool:
	return _popup.visible


func _fill_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	_list.add_child(_heading("Web problems", "Errors and warnings of the web. They update as you edit it."))
	var problems := web_problems()
	if problems.is_empty():
		_list.add_child(_muted("None."))
	for issue in problems:
		var node_id := model.issue_node_id(issue)
		var tip := "Click to show the node." if node_id >= 0 else ""
		var row := _row(issue.severity == "error", String(issue.message), "", 1, node_id, tip)
		# A lane resource nothing creates (its create slot is gone): it can only be removed from here.
		var uncreated := model.uncreated_resource_of(issue)
		if uncreated != null:
			var remove := Button.new()
			remove.text = "Remove %s" % WeaverModel.display_name(uncreated)
			remove.tooltip_text = "Remove the resource %s, its bindings and what it provides." % uncreated.resource_name
			remove.pressed.connect(model.remove_lane_resource.bind(uncreated))
			row.get_child(0).add_child(remove)
		_list.add_child(row)

	_list.add_child(HSeparator.new())
	var header := HBoxContainer.new()
	header.add_child(_heading("Reported errors", "Actions that failed, oldest first. They stay until you clear them."))
	var clear := Button.new()
	clear.text = "Clear"
	clear.tooltip_text = "Clear the reported errors (web problems stay until they are fixed)."
	clear.disabled = reported.is_empty()
	clear.pressed.connect(clear_reported)
	header.add_child(clear)
	_list.add_child(header)
	if reported.is_empty():
		_list.add_child(_muted("None."))
	for entry in reported:
		_list.add_child(_row(true, entry.text, entry.time, entry.count, -1, ""))

func _row(error: bool, text: String, time: String, count: int, node_id: int, tip: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", WeaverStyle.box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 0, 4, 4))
	panel.tooltip_text = tip
	panel.set_meta("node_id", node_id)
	if node_id >= 0:
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(func(event: InputEvent):
			var mb := event as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				focus_problem(node_id))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var icon := _icon("StatusError" if error else "StatusWarning")
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 200
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	if count > 1:
		row.add_child(_label(WeaverStyle.INVALID, "×%d" % count))
	if not time.is_empty():
		row.add_child(_label(WeaverStyle.MUTED_TEXT, time))
	return panel

# Shows the card a problem is about and closes the list.
func focus_problem(node_id: int) -> void:
	if canvas != null and node_id >= 0:
		canvas.focus_node(node_id)
	_popup.hide()

func _heading(text: String, tip: String) -> Label:
	var label := Label.new()
	label.text = text
	label.tooltip_text = tip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	return label

func _muted(text: String) -> Label:
	return _label(WeaverStyle.MUTED_TEXT, text)

func _label(color: Color, text := "") -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if color.a > 0.0:
		label.add_theme_color_override("font_color", color)
	return label

func _icon(icon_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = WeaverStyle.editor_icon(icon_name)
	rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
