extends ConfirmationDialog

var grid=GridContainer.new()
var info=Label.new()

func _init():
	ok_button_text="应用"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	var box=VBoxContainer.new()
	add_child(box)
	grid.columns=2
	box.add_child(grid)
	info.custom_minimum_size.x=340
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)

func row(label,control):
	var field=Label.new()
	field.text=label
	grid.add_child(field)
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x=168
	grid.add_child(control)
	return control

func number(label,value,lo=0.0,hi=1.0,step=0.01):
	var spin=SpinBox.new()
	spin.min_value=lo
	spin.max_value=hi
	spin.step=step
	spin.value=value
	return row(label,spin)

func choice(label,items,selected):
	var menu=OptionButton.new()
	menu.fit_to_longest_item=false
	for item in items: menu.add_item(item)
	menu.select(selected)
	return row(label,menu)

func open(host,caption,action):
	host.playing=false
	host.dialog_open=true
	title=caption
	host.add_child(self)
	canceled.connect(host.close_dialog.bind(self))
	confirmed.connect(func():
		var problem=action.call()
		if problem=="": host.close_dialog(self)
		else: info.text=problem)
	popup_centered()
