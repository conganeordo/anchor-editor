extends Tree
## The document stores bottom to top. The tree displays top to bottom.
signal move_requested(source, destination, group)
var order=[]
var blocked:Callable
var dragging_layer=false

# Godot may pass the hardware mouse position to drag handlers even when
# the viewport received a transformed or synthetic pointer event.
var pointer=Vector2.ZERO
func _input(event):
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		pointer=make_input_local(event).position

func _get_drag_data(at):
	if blocked.call() or get_column_at_position(at)!=0: return null
	var item=get_item_at_position(at)
	if not item or item.get_metadata(0)==null: return null
	var preview=PanelContainer.new()
	var row=HBoxContainer.new()
	preview.add_child(row)
	var icon=TextureRect.new()
	icon.texture=item.get_icon(0)
	row.add_child(icon)
	var title=Label.new()
	title.text=item.get_text(0)
	row.add_child(title)
	set_drag_preview(preview)
	drop_mode_flags=DROP_MODE_INBETWEEN|DROP_MODE_ON_ITEM
	dragging_layer=true
	return {"layer_tree":get_instance_id(),"source":item.get_metadata(0)}

func _notification(what):
	if what==NOTIFICATION_DRAG_END and dragging_layer:
		drop_mode_flags=DROP_MODE_DISABLED
		dragging_layer=false

func target(_at,data):
	var at=pointer
	if blocked.call() or not data is Dictionary or data.get("layer_tree")!=get_instance_id(): return []
	var item=get_item_at_position(at)
	if not item: return []
	var source=data.source
	var other=item.get_metadata(0)
	var section=get_drop_section_at_position(at)
	if other==null:
		if not item.get_first_child(): return []
		other=item.get_first_child().get_metadata(0)
		return [source,order.find(other)+int(order.find(source)>order.find(other)),item.get_text(0)]
	if other==source: return []
	# A central drop places the dragged row where the target was.
	other=order.find(other)
	var final_index=other
	if section==-1 and order.find(source)>other: final_index+=1
	if section==1 and order.find(source)<other: final_index-=1
	var parent=item.get_parent()
	return [source,final_index,"" if parent==get_root() else parent.get_text(0)]

func _can_drop_data(at,data):
	return not target(at,data).is_empty()

func _drop_data(at,data):
	var command=target(at,data)
	if not command.is_empty(): move_requested.emit(command[0],command[1],command[2])
