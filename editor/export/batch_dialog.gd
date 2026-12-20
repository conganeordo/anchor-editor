extends ConfirmationDialog
const Batch=preload("batch.gd")
var clips={}
var fields={}
var limit=SpinBox.new()
var pad=SpinBox.new()
var report=RichTextLabel.new()
var host
var config

func options():
	var result={"titles":[],"limit":int(limit.value),"pad":int(pad.value)}
	for key in fields: result[key]=fields[key].button_pressed
	for key in clips:
		if clips[key].button_pressed: result.titles.append(key)
	return result

func toggle(box,label,initial):
	var item=CheckBox.new()
	item.text=label
	item.button_pressed=initial
	box.add_child(item)
	return item

func show_for(e):
	host=e
	host.add_child(self)
	host.playing=false
	host.dialog_open=true
	title="批量导出 · 按片段分目录"
	ok_button_text="检查并选择目录"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	var box=VBoxContainer.new()
	add_child(box)
	var all=toggle(box,"全选片段",true)
	var scroll=ScrollContainer.new()
	scroll.custom_minimum_size.y=135
	box.add_child(scroll)
	var list=VBoxContainer.new()
	scroll.add_child(list)
	for key in host.r.clips: clips[key]=toggle(list,key,true)
	all.toggled.connect(func(on):
		for check in clips.values(): check.button_pressed=on)
	var row=HBoxContainer.new()
	box.add_child(row)
	for pair in [["png","PNG 序列"],["motion","烘焙动作"],["sheet","图集"],["markers","挂点"],["loop","图集循环"]]:
		fields[pair[0]]=toggle(row,pair[1],pair[0] in ["motion","sheet","loop"])
	var numbers=HBoxContainer.new()
	box.add_child(numbers)
	for pair in [[limit,"图集边长上限",16,8192,4096],[pad,"每侧边距",0,256,2]]:
		var label=Label.new()
		label.text=pair[1]
		numbers.add_child(label)
		var spin=pair[0]
		spin.min_value=pair[2]
		spin.max_value=pair[3]
		spin.value=pair[4]
		numbers.add_child(spin)
	report.custom_minimum_size=Vector2(500,110)
	box.add_child(report)
	var quality=Button.new()
	quality.text="逐帧质量体检 · 预览 / 烘焙 / 过渡"
	box.add_child(quality)
	quality.pressed.connect(func():
		var opts=options()
		if opts.titles.is_empty():
			report.text="至少选择一个片段"
			return
		var editor=host
		editor.close_dialog(self)
		preload("quality_dialog.gd").open.call_deferred(editor,opts.titles,opts.loop))
	report.text="使用各片段的取景与导出范围。检查后显示错误和提示。"
	confirmed.connect(review)
	canceled.connect(host.close_dialog.bind(self))
	popup_centered(Vector2i(560,440))

func review():
	var next=options()
	var result=Batch.check(host.r,next)
	var lines=[]
	for msg in result.errors: lines.append("错误 · "+msg)
	for msg in result.notes: lines.append("提示 · "+msg)
	report.text="\n".join(lines) if lines else "检查通过"
	if not result.errors.is_empty(): return
	if config!=next:
		config=next
		ok_button_text="继续 · 选择目录"
		return
	var picker=FileDialog.new()
	host.add_child(picker)
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_OPEN_DIR
	picker.title="选择批量导出目录"
	picker.canceled.connect(host.close_dialog.bind(picker))
	var editor=host
	var job=Batch.new(host.r,next)
	picker.dir_selected.connect(func(dir):
		editor.close_dialog(picker)
		editor.ExportActions.export_frames(editor,dir,job))
	hide()
	queue_free()
	picker.popup_centered_ratio(0.7)
