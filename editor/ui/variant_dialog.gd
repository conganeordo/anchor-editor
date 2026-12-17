extends AcceptDialog
const Library=preload("res://editor/rigging/variants.gd")
var editor:WeakRef
var e:
	get: return editor.get_ref()
var layer:
	get: return e.r.layers[index]
var index=-1
var list=ItemList.new()
var info=Label.new()
var label=LineEdit.new()
var alternate=OptionButton.new()
var up:Button
var down:Button
var remove:Button
var slot=0

func action(container,text,fn):
	var b=Button.new()
	b.text=text
	b.pressed.connect(fn)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	container.add_child(b)
	return b

func init(owner_ref):
	editor=weakref(owner_ref)
	index=e.stage.selected
	name="VariantLibrary"
	title="贴图库 · "+layer.title
	ok_button_text="关闭"
	confirmed.connect(close)
	canceled.connect(close)
	var body=VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	list.name="Variants"
	list.custom_minimum_size=Vector2(480,182)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	list.item_selected.connect(select_slot)
	list.item_activated.connect(use_slot)
	body.add_child(list)
	body.add_child(info)
	var names=HBoxContainer.new()
	body.add_child(names)
	label.name="VariantName"
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	names.add_child(label)
	label.text_submitted.connect(func(_text): save_name())
	action(names,"保存名称",save_name)
	var row=HBoxContainer.new()
	body.add_child(row)
	action(row,"应用到当前帧",func():use_slot(slot))
	action(row,"原位替换…",replace_file)
	up=action(row,"上移",move_slot.bind(-1))
	down=action(row,"下移",move_slot.bind(1))
	var danger=HBoxContainer.new()
	body.add_child(danger)
	var caption=Label.new()
	caption.text="删除后改用"
	danger.add_child(caption)
	alternate.fit_to_longest_item=false
	alternate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	danger.add_child(alternate)
	remove=action(danger,"删除所选贴图…",confirm_remove)
	rebuild(layer.variant)

func close():
	e.close_dialog(self)

func rebuild(selected):
	list.clear()
	for i in layer.assets.size():
		var img=layer.assets[i]
		var size=img.tex.get_size()
		var text=("●  " if layer.variant==i else "     ")+Library.label(layer,i)+"    ·    %d × %d"%[size.x,size.y]
		list.add_item(text,img.thumbnail)
	list.select(selected)
	list.ensure_current_is_visible()
	select_slot(selected)

func select_slot(i):
	slot=i
	label.text=Library.label(layer,i)
	info.text=Library.references(e.r,index,i)
	up.disabled=i==0
	down.disabled=i+1>=layer.assets.size()
	alternate.clear()
	for j in layer.assets.size():
		if j!=slot: alternate.add_item(Library.label(layer,j),j)
	remove.disabled=alternate.item_count==0

func save_name():
	var title_text=label.text.strip_edges()
	if title_text.is_empty() or title_text==Library.label(layer,slot): return
	e.remember()
	Library.ensure_labels(layer)
	layer.asset_names[slot]=title_text
	rebuild(slot)
	e.refresh("贴图已重命名")

func use_slot(i):
	close()
	e.apply_variant(i)

func replace_file():
	close()
	e.replace_slot=slot
	e.browse.call_deferred("replace")

func move_slot(dir):
	var next=slot+dir
	if next<0 or next>=layer.assets.size(): return
	e.remember()
	e.timeline.reset()
	Library.move(e.r,index,slot,next)
	rebuild(next)
	e.refresh("贴图已排序，所有片段和套装同步更新")

func confirm_remove():
	var fallback=alternate.get_selected_id()
	if fallback<0: return
	var d=ConfirmationDialog.new()
	d.title="删除贴图"
	d.dialog_text="删除「"+Library.label(layer,slot)+"」？\n"+info.text+"\n所有引用将改用「"+Library.label(layer,fallback)+"」。"
	d.ok_button_text="删除并替换引用"
	d.cancel_button_text="取消"
	add_child(d)
	d.canceled.connect(d.queue_free)
	d.confirmed.connect(func():
		d.queue_free()
		e.remember()
		e.timeline.reset()
		Library.remove(e.r,index,slot,fallback)
		rebuild(layer.variant)
		e.refresh("已删除贴图，所有片段和套装同步更新"))
	d.popup_centered()
